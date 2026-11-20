{
  lib,
  config,
  mares,
  ...
}:

let
  cfg = config.mares.starr;

  # Custom Format overrides for device compatibility and quality preferences
  # - Samsung TV: Supports HDR10+, Dolby Vision
  # - Apple devices (iPhone/iPad/Mac): Limited DV support (Profile 5/8 with CMv2.9 only)
  #
  # Quality priority: 4K German DL > 4K English > 1080p German DL > 1080p English
  # This is achieved by scoring 2160p (+15000) higher than German DL (+11000)
  #
  # Based on TRaSH Guide: https://trash-guides.info/Radarr/radarr-setup-quality-profiles-german-en/

  # Radarr custom formats
  radarrCustomFormats = profileName: [
    # German 2160p Booster - ensures 4K is always preferred over 1080p regardless of language
    # Score +15000 > German DL +11000, so: 4K English (+15000) > 1080p German DL (+11000)
    {
      trash_ids = [ "cc7b1e64e2513a6a271090cdfafaeb55" ]; # German 2160p Booster
      assign_scores_to = [
        {
          name = profileName;
          score = 15000;
        }
      ];
    }
    # HDR catch-all - required for proper HDR scoring
    {
      trash_ids = [ "493b6d1dbec3c3364c59d7607f7e3405" ]; # HDR
      assign_scores_to = [
        {
          name = profileName;
          score = 500;
        }
      ];
    }
    # HDR10+ Boost - Samsung TV supports HDR10+
    {
      trash_ids = [ "caa37d0df9c348912df1fb1d88f9273a" ]; # HDR10+ Boost
      assign_scores_to = [
        {
          name = profileName;
          score = 100;
        }
      ];
    }
    # Block DV without HDR fallback - prevents playback issues on Apple devices
    {
      trash_ids = [ "923b6abef9b17f937fab56cfcf89e1f1" ]; # DV (WEBDL)
      assign_scores_to = [
        {
          name = profileName;
          score = -10000;
        }
      ];
    }
  ];

  # Sonarr custom formats (different trash_ids than Radarr!)
  sonarrCustomFormats = profileName: [
    # German 2160p Booster - ensures 4K is always preferred over 1080p regardless of language
    {
      trash_ids = [ "b493cd40d8a3bbf2839127a706bdb673" ]; # German 2160p Booster
      assign_scores_to = [
        {
          name = profileName;
          score = 15000;
        }
      ];
    }
    # HDR catch-all
    {
      trash_ids = [ "505d871304820ba7106b693be6fe4a9e" ]; # HDR
      assign_scores_to = [
        {
          name = profileName;
          score = 500;
        }
      ];
    }
    # HDR10+ Boost
    {
      trash_ids = [ "0c4b99df9206d2cfac3c05ab897dd62a" ]; # HDR10+ Boost
      assign_scores_to = [
        {
          name = profileName;
          score = 100;
        }
      ];
    }
    # Block DV without HDR fallback
    {
      trash_ids = [ "9b27ab6498ec0f31a3353992e19434ca" ]; # DV (WEBDL)
      assign_scores_to = [
        {
          name = profileName;
          score = -10000;
        }
      ];
    }
  ];

  # Anime Dual Audio boost - prefers Japanese+English dual-audio releases a tier
  # above equivalent Japanese-only releases (TRaSH anime guide "prefer a tier above" option)
  # https://trash-guides.info/Sonarr/sonarr-setup-quality-profiles-anime/#dual-audio-scoring
  radarrAnimeCustomFormats = profileName: [
    {
      trash_ids = [ "4a3b087eea2ce012fcc1ce319259a3be" ]; # Anime Dual Audio
      assign_scores_to = [
        {
          name = profileName;
          score = 101;
        }
      ];
    }
  ];

  sonarrAnimeCustomFormats = profileName: [
    {
      trash_ids = [ "418f50b10f1907201b6cfdf881f467b7" ]; # Anime Dual Audio
      assign_scores_to = [
        {
          name = profileName;
          score = 101;
        }
      ];
    }
  ];

  # Quality profile with merged 4K + 1080p qualities (no 720p, no Remux)
  # Allows 1080p as fallback when 4K isn't available, upgrades to 4K when it becomes available
  # Must use "Merged QPs" name to satisfy template's until_quality setting
  mergedQualities = [
    {
      name = "Merged QPs";
      qualities = [
        "Bluray-2160p"
        "WEBDL-2160p"
        "WEBRip-2160p"
        "Bluray-1080p"
        "WEBDL-1080p"
        "WEBRip-1080p"
      ];
    }
  ];
in
{
  config = lib.mkIf (cfg.enable && cfg.recyclarr.enable) {

    services.recyclarr = {
      configuration = {
        #
        # RADARR - Movies
        #
        radarr = {
          starr-radarr-01 = {
            base_url = mares.infrastructure.nodes.starr-radarr-01.proxy.url;
            api_key._secret = "/run/secrets/radarr-api_key";

            delete_old_custom_formats = true;

            media_naming = {
              folder = "jellyfin-tmdb";
              movie = {
                rename = true;
                standard = "jellyfin-tmdb";
              };
            };

            quality_definition.type = "movie";

            # Guide-backed profiles (Recyclarr v8); names kept so the existing profiles are reused
            quality_profiles = [
              # Prefers German DL, falls back to English; 4K encodes (~20GB) instead of Remux (~50GB)
              # Priority: 4K German DL > 4K English > 1080p German DL > 1080p English
              {
                trash_id = "27cc3d153c0a799fd139ef1ff4c4cc42"; # [German] UHD Bluray + WEB
                name = "UHD Bluray + WEB (GER)";
                reset_unmatched_scores.enabled = true;
                qualities = mergedQualities;
              }
              {
                trash_id = "722b624f9af1e492284c4bc842153a38"; # [Anime] Remux-1080p
                name = "Remux-1080p - Anime";
                reset_unmatched_scores.enabled = true;
              }
            ];

            # Optional groups the v7 German include templates used to sync
            custom_format_groups.add = [
              { trash_id = "ff204bbcecdd487d1cefcefdbf0c278d"; } # [Optional] Golden Rule UHD
              { trash_id = "0ca61b4b233178d07113082a7acff72d"; } # [Unwanted] Unwanted Formats German
            ];

            # Custom format overrides for resolution priority and device compatibility
            custom_formats =
              radarrCustomFormats "UHD Bluray + WEB (GER)" ++ radarrAnimeCustomFormats "Remux-1080p - Anime";
          };
        };

        #
        # SONARR - Series
        #
        sonarr = {
          starr-sonarr-01 = {
            base_url = mares.infrastructure.nodes.starr-sonarr-01.proxy.url;
            api_key._secret = "/run/secrets/sonarr-api_key";

            delete_old_custom_formats = true;

            media_naming = {
              series = "jellyfin-tvdb";
              episodes = {
                rename = true;
              };
            };

            quality_definition.type = "series";

            quality_profiles = [
              {
                trash_id = "3b0fa37fddaaefc931b75f2889d4b4f5"; # [German] UHD Bluray + WEB
                name = "UHD Bluray + WEB (GER)";
                reset_unmatched_scores.enabled = true;
                qualities = mergedQualities;
              }
              {
                trash_id = "20e0fc959f1f1704bed501f23bdae76f"; # [Anime] Remux-1080p
                name = "Remux-1080p - Anime";
                reset_unmatched_scores.enabled = true;
              }
            ];

            custom_format_groups.add = [
              { trash_id = "e3f37512790f00d0e89e54fe5e790d1c"; } # [Optional] Golden Rule UHD
              { trash_id = "6f0872eebfc95b1f93474b7ac866ced0"; } # [Unwanted] Unwanted Formats German
            ];

            # Custom format overrides for resolution priority and device compatibility
            custom_formats =
              sonarrCustomFormats "UHD Bluray + WEB (GER)" ++ sonarrAnimeCustomFormats "Remux-1080p - Anime";
          };
        };
      };

      user = cfg.recyclarr.user;
      group = cfg.group;
    };
  };
}
