# Paperless-ngx

> **Type:** PRD | **Created:** 2026-11

## Overview

Self-hosted document archive with paperless-ngx. Goal: stop hunting for paper, every relevant document is digital, searchable and sorted automatically, without manual categorization in binders. Paper originals are kept, filed only by archive serial number (ASN).

Go-live: **2026-12-01**. No backlog digitization: older papers stay in the existing folders and are scanned only when needed (scan on touch).

## Rollout Order

1. Monthly `restic check` for all jobs in `modules/backup/restic` (separate change, see [restic.md](restic.md))
2. paperless build: TrueNAS dataset, VM, module, role, backup, alerts
3. Trial with test documents
4. Go-live on 2026-12-01 with manual upload (phone, Mac)
5. Mail import via `mailbridge-01` shortly after
6. Later, undecided: Amazon and portal invoices via scrape-dojo

## VM Configuration

| Setting | Value |
|---------|-------|
| Hostname | `paperless-01` |
| VLAN | VM VLAN (`dns.vlan = "vm"`) |
| Resources | 2 cores, 4 GB RAM |
| Proxy | `paperless.mares.id` |
| Remote access | Tailscale only |
| Service | NixOS `services.paperless` with `configureTika` (Tika + Gotenberg) |

## Architecture

```
phone (Swift Paperless) ─┐
Mac / browser ───────────┼──▶ paperless-01 ──▶ Postgres on db-01 (pgbouncer, session mode)
mailbridge-01 (push) ────┘        │          ──▶ Redis (local)
                                  │
                                  └──NFS──▶ TrueNAS dataset `paperless` (media, encrypted)
```

### Storage

| Data | Location | Reason |
|------|----------|--------|
| Media (originals, archive PDFs, thumbnails) | TrueNAS dataset `/mnt/storage01/paperless` via NFS | Space, NAS is the storage tier |
| Consume dir | Local on the VM | inotify does not work reliably over NFS |
| Data dir (search index, classifier) | Local on the VM | Fast, rebuildable |
| Database | Postgres on db-01 | Same pattern as the *arr apps and atuin |
| Redis (Celery broker, live UI updates) | Local on the VM | Temporary state only; one instance per application, no shared Redis |

- New mount `paperless` in `modules/storage/truenas.nix` next to `media` and `scrypted`; paperless waits for the mount.
- Dataset uses TrueNAS encryption with automatic unlock; the key is exported once and stored in 1Password.
- The NFS export is restricted to the IP of `paperless-01`.

### Database

- Postgres on db-01 through pgbouncer with `pool_mode = "session"` (like seerr).
- Optionally add `paperless` to the databases in `roles/postgres-backup.nix`.

### Security

- TOTP 2FA for every account, no SSO.
- Secrets in sops vault item `paperless`: DB password, admin password, `secret_key`, later the upload token for the mail pusher.

## Backup

| Layer | Purpose |
|-------|---------|
| paperless trash (e.g. 30 days) | Undo for deleted documents, including metadata |
| Daily `document_exporter --compare-checksums` incl. archive files → restic job to TrueNAS (`/mnt/storage01/backups`, replicated to nas-02) | Consistent, version independent backup of files and metadata |
| Monthly `restic check --read-data-subset` | Proves the repo is readable (instead of a restore test) |

- No ZFS snapshots for paperless: a file from a snapshot is useless without the matching database rows.
- Archive files are part of the export so an import does not need to re-run OCR.
- Retention: 7 daily, 4 weekly, 12 monthly, yearly for 10 years.
- Offsite later via TrueNAS → Proton Drive.
- Ransomware protection for all restic repos: ZFS snapshots of the TrueNAS backups dataset (separate TODO).

## Monitoring

Grafana → ntfy `alerts` topic for: blackbox probe of `paperless.mares.id`, failed systemd units, NFS mount missing, exporter or restic job failed, consume errors.

## Documents and Paper Workflow

- **Scan:** everything whose information might be needed again; no advertising or junk.
- **Originals:** kept. Every kept original gets an ASN sticker and goes into one binder sequence, filed purely by number. paperless does all sorting.
- **Inbox:** every new document gets the `Inbox` tag automatically; reviewed weekly (correspondent, type, person), then the tag is removed. This is how the classifier learns.
- **Input:** phone (Swift Paperless), Epson XP-6000 flatbed via the Mac, web UI. No scanner purchase for now; the Brother ADS-4300N (scan to SFTP) is the candidate if volume grows.

### ASN Labels

- Avery Zweckform L4731REV-25 (25.4 × 10 mm, 189 per sheet, universal, works with inkjet).
- Generated as QR codes with the [ASN label generator](https://maksimkurb.github.io/asn-barcode-label-generator).
- Settings: `PAPERLESS_CONSUMER_ENABLE_BARCODES`, `PAPERLESS_CONSUMER_ENABLE_ASN_BARCODE`, `PAPERLESS_CONSUMER_BARCODE_UPSCALE=1.5`, `PAPERLESS_CONSUMER_BARCODE_DPI=600`.

### OCR

- Languages `deu+eng`.
- Born-digital PDFs are not re-OCRed (`skip`/`skip_noarchive`); scans get the full treatment, archive format PDF/A.

### Storage Path

```
{{ created_year }}/{{ correspondent }}/{{ created }} {{ title }}
```

### Taxonomy (draft, still open)

| Kind | Values |
|------|--------|
| Person tags | `Person: ota`, `Person: conny`, `Person: ina`, `Person: family` |
| Document types | Invoice, Contract, Official Notice, Payslip, Bank Statement, Insurance Policy, Medical, Receipt, Letter, Certificate |
| Area tags | Tax, Home, Car, Insurance, Health, Finance, Work |
| Status tags | Inbox, To do, Warranty |
| Correspondents | Created on the fly |
| Custom fields | `Email From`, `Email Received`, `Email Subject`, `Email Link` (mail import); later `Amount`, `Due date`, `Warranty until` |

English names; paperless translates only its UI, not user-defined values. Saved view "Tax + year" for the tax return. Accounts for Conny and Ina come later; person tags plus a workflow set the permissions.

## Mail Import (`mailbridge-01`)

Proton has no plain IMAP, and every IMAP login sees the whole mailbox. paperless therefore never gets mail credentials: a separate VM pushes invoices to the paperless API.

```
Proton ⇄ [mailbridge-01: Proton Bridge (127.0.0.1) + mail pusher] ──HTTPS──▶ paperless API
```

### VM

- No inbound services except SSH, egress only to Proton and the paperless API.
- vTPM with `systemd-creds` for its secrets; excluded from PBS backups (rebuild means logging Bridge in again).
- Proton Bridge (`services.protonmail-bridge`) in normal mode, logged into the existing account. Split address mode gains nothing because vendors keep sending to the main address.

### Flow

1. Proton filters (known senders) plus manual moves put invoices into the folder `Paperless`.
2. The pusher waits with IMAP IDLE on `Folders/Paperless` only.
3. Each PDF attachment is uploaded as its own document via `POST /api/documents/post_document/` with an upload-only paperless user token. Mails without attachments are uploaded as `.eml` (rendered by Gotenberg).
4. After the consume task finished, the pusher sets the custom fields `Email From`, `Email Received`, `Email Subject` and adds a note with the email text. `created` and correspondent are left to paperless.
5. `Email Link`: Proton web URL built from the Bridge `X-Pm-Internal-Id` header. Unverified, test first; fallback is a `Message-ID` text field.
6. Processed mail moves to `Paperless/Processed`; on failure it stays in `Paperless` and an ntfy alert is sent.

Email invoices go only through the folder, never additionally through the phone, to avoid duplicates.

### Pusher

- Rust (`async-imap`, `reqwest`), source and Nix build in `packages/paperless-mail-pusher/`.
- Hardened systemd service: `DynamicUser`, `LoadCredential`, restrictive sandbox.

## Considered Alternatives

| Option | Why Not |
|--------|---------|
| Papra, Docspell, Mayan EDMS | No ASN, classifier or workflows (Papra); JVM and complex (Docspell); enterprise overkill (Mayan) |
| paperless pulls mail via IMAP | paperless would hold credentials for the whole mailbox |
| Separate Proton account for invoices | Costs a Business seat |
| Forward to an external mailbox | Breaks Proton end-to-end encryption |
| Shell/curl or Python pusher | User preference: Rust |
| ZFS snapshots for paperless | Restored files lack their database rows |
| Shared Redis | Only one consumer; Redis recommends one instance per application |
| Lighter replacement for Tika + Gotenberg | None covers Office files and `.eml` |

## Open Questions

- Final taxonomy
- Accounts and permissions for Conny and Ina
- scrape-dojo for Amazon and portal invoices
- Whether the Proton web deep link works (`Email Link`)
