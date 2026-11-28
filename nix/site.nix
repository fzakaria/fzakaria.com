# `nix build` -- the Jekyll build, and the tree the pages workflow deploys.
{
  pkgs,
  self,
}: let
  fs = pkgs.lib.fileset;

  # The readership page's data from the pinned release, or null before the
  # first release; see nix/readership-data.nix.
  readershipJson = import ./readership-data.nix {inherit pkgs;};
in
  pkgs.stdenv.mkDerivation {
    name = "fzakaria.com";
    version = "0.1.0";
    src = fs.toSource {
      root = ../.;
      fileset = fs.unions [
        ../Gemfile
        ../Gemfile.lock
        ../index.md
        ../keybase.txt
        ../old_blog.md
        ../publickey.txt
        ../readership.md
        ../styleguide.md
        ../talks.md
        ../_config.yml
        ../_data
        ../_sass
        ../assets
        ../_posts
        ../_old_blog
        ../_layouts
        ../_includes
        ../_plugins
      ];
    };
    env = {
      # The sandbox has no /etc/zoneinfo, so the `timezone:` in _config.yml
      # (which just sets TZ) silently resolves to UTC and every post whose
      # local time is late enough gets its permalink bumped a day forward.
      TZDIR = "${pkgs.tzdata}/share/zoneinfo";
      # Same shape of problem as TZDIR: the sandbox has no locale, so Ruby
      # falls back to US-ASCII and tags anything it reads from a
      # subprocess with it -- correct UTF-8 bytes under a wrong label, and
      # the first regex to meet a `→` raises. The plugins name their own
      # encodings and do not depend on this; it is here so that the next
      # thing to shell out does not have to learn the lesson again.
      # C.UTF-8 is built into glibc, so this costs no locale archive.
      LANG = "C.UTF-8";
      # Where `dot` finds the fonts it measures labels with; see nix/fonts.nix.
      FONTCONFIG_FILE = pkgs.blog-fonts.conf;
      # The same font again, for the renderer that cannot read the file above.
      PLOTNINE_FONT = pkgs.blog-fonts.file;
      JEKYLL_ENV = "production";
      PAGES_ENV = "production";
      PAGES_REPO_NWO = "fzakaria/fzakaria.com";
      JEKYLL_BUILD_REVISION = self.rev or self.dirtyRev or "dirty";
      JEKYLL_STORE_PATH = placeholder "out";
    };

    buildInputs = [
      pkgs.blog-ruby.envMinimal
      pkgs.blog-ruby.ruby
    ];

    nativeBuildInputs = pkgs.blog-render-tools;

    # Every file in the store carries mtime=1, and jekyll-sitemap stamps
    # a static file's <lastmod> from its mtime (posts and pages get theirs
    # from front matter instead). Under the `timezone:` set above that
    # prints as 1969-12-31T16:00:01-08:00, a pre-1970 date that Google
    # Search Console rejects with "An invalid date was found", taking the
    # whole sitemap with it. Restamp the tree with the flake's own
    # last-modified time: one date per revision, so the build stays
    # reproducible, and one the sitemap schema accepts. This hangs off
    # patchPhase rather than preBuild because buildPhase below is a
    # literal string, which replaces the phase's runHook calls with it.
    postPatch =
      ''
        find . -type f -exec touch -d @${toString self.lastModified} {} +
      ''
      # _data/readership.json is git-ignored, so the source never carries it;
      # the build supplies the one generated from the pinned release.
      + pkgs.lib.optionalString (readershipJson != null) ''
        cp ${readershipJson} _data/readership.json
      '';

    # Jekyll's `site.time` is the wall clock unless the configuration names a
    # time, and jekyll-feed writes `site.time` into the <updated> of feed.xml.
    # Two builds of one revision then differed in that one line, and every
    # deploy handed feed readers a changed feed with the same posts in it.
    # A second configuration file sets the time to the flake's last-modified
    # time, for the reason postPatch gives: one date per revision. Jekyll
    # also hides posts dated after `site.time`, which `future: true` in
    # _config.yml turns off.
    buildPhase = ''
      printf 'time: %s\n' \
        "$(date --utc --date=@${toString self.lastModified} --iso-8601=seconds)" \
        > "$NIX_BUILD_TOP/build-time.yml"

      jekyll build --config "_config.yml,$NIX_BUILD_TOP/build-time.yml"
    '';
    installPhase = ''
      mkdir -p $out
      cp -r _site/* $out
    '';
  }
