conf=/etc/mosquitto_ctrl.conf

if [[ ${1:-} != add-client ]]; then
  exec mosquitto_ctrl -o "$conf" "$@"
fi

usage() {
  cat >&2 <<'EOF'
Usage: mctl add-client <client> [--group <name>] [--pub P]... [--recv P]... [--sub P]...
                       [--password-file F]

Ensures role <name>-access with the given ACLs, group <name>-devices and the
client as its member. <name> defaults to <client>. Existing pieces are kept.
Without --password-file a new client is prompted for its password.
EOF
  exit 1
}

shift
[[ $# -ge 1 && ${1:0:1} != - ]] || usage
client=$1
shift

name=$client
password_file=""
acls=()
while [[ $# -gt 0 ]]; do
  [[ $# -ge 2 ]] || usage
  case $1 in
    --group) name=$2 ;;
    --pub) acls+=(publishClientSend "$2") ;;
    --recv) acls+=(publishClientReceive "$2") ;;
    --sub) acls+=(subscribePattern "$2") ;;
    --password-file) password_file=$2 ;;
    *) usage ;;
  esac
  shift 2
done

role=$name-access
group=$name-devices

if [[ -n $password_file && ! -r $password_file ]]; then
  echo "Cannot read password file: $password_file" >&2
  exit 1
fi

# mosquitto_ctrl asks for the admin password on every call, ask once and hand it over
# via a private options file instead of -P, which would show up in ps
read -rsp "Dynamic Security admin password: " admin_password
echo
if [[ $admin_password == *" "* ]]; then
  echo "Admin passwords with spaces are not supported by mosquitto_ctrl options files" >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
chmod 700 "$tmp"
{
  cat "$conf"
  printf -- '-P %s\n' "$admin_password"
} >"$tmp/ctrl.conf"

ctl() {
  mosquitto_ctrl -o "$tmp/ctrl.conf" dynsec "$@"
}

# Tolerates "already exists"/"already in group" so re-runs are no-ops
ensure() {
  local out
  if ! out=$(ctl "$@" 2>&1); then
    if grep -qi "already" <<<"$out"; then
      return 0
    fi
    echo "mctl dynsec $*: $out" >&2
    exit 1
  fi
}

has() {
  ctl "$1" | grep -qxF "$2"
}

if [[ ${#acls[@]} -gt 0 ]]; then
  if ! has listRoles "$role"; then
    echo "Creating role $role"
    ctl createRole "$role"
  fi
  for ((i = 0; i < ${#acls[@]}; i += 2)); do
    echo "Allowing ${acls[i]} ${acls[i + 1]} on $role"
    ensure addRoleACL "$role" "${acls[i]}" "${acls[i + 1]}" allow
  done
  if ! has listGroups "$group"; then
    echo "Creating group $group"
    ctl createGroup "$group"
  fi
  ensure addGroupRole "$group" "$role"
elif ! has listGroups "$group"; then
  echo "Group $group does not exist, pass ACLs to create it" >&2
  exit 1
fi

if has listClients "$client"; then
  echo "Client $client exists"
  if [[ -n $password_file ]]; then
    echo "Setting password of $client from $password_file"
    ctl setClientPassword "$client" "$(<"$password_file")"
  fi
elif [[ -n $password_file ]]; then
  echo "Creating client $client"
  ctl createClient "$client" -p "$(<"$password_file")"
else
  echo "Creating client $client"
  ctl createClient "$client"
fi

ensure addGroupClient "$group" "$client"
ctl getClient "$client"
