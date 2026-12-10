# System packages and Flatpak apps. Kept as one list each (not split per
# topic) so their order -- and with it the system's build hash -- doesn't
# depend on how the other modules are arranged.
{ pkgs, ... }:

let
  # protonhax isn't in nixpkgs (open request: NixOS/nixpkgs#368812) -- it's
  # a single upstream bash script (jcnils/protonhax) that lets a separate
  # program run inside an already-running Steam game's Proton/Wine
  # environment. AlecaFrame's own Linux install docs require it: Warframe's
  # launch options call `protonhax init %command%`, and AlecaFrame/Overwolf
  # then get launched into that same prefix via `protonhax exec`.
  protonhax = pkgs.stdenvNoCC.mkDerivation {
    pname = "protonhax";
    version = "unstable-2024";
    src = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/jcnils/protonhax/main/protonhax";
      sha256 = "sha256-QSe/mW8GjH6CX1TnO/RiHJIffrv6uZZmD8+IN2Z5In8=";
    };
    dontUnpack = true;
    installPhase = ''
      install -Dm755 $src $out/bin/protonhax
    '';
  };

  # WFHelper (github.com/WFHelper/WFHelper): Warframe companion with
  # inventory pricing from warframe.market, a relic reward scanner and world
  # state. Native Linux (an Electron AppImage), unlike AlecaFrame, which
  # needs Overwolf in the game's Proton prefix. Not in nixpkgs.
  #
  # Unpacked and patched to run directly, not wrapped with
  # appimageTools.wrapType2: that runs it in a bubblewrap sandbox with its own
  # user namespace, and from there the kernel won't let it read the memory
  # of Warframe (in Steam's own sandbox) -- which it needs for "Read from the
  # running game", the inventory login token. See ptrace_scope in
  # ./gaming.nix. Its built-in updater can't replace a store path: to
  # update, bump version and hash here.
  wfhelper =
    let
      pname = "wfhelper";
      version = "2.1.1";
      src = pkgs.fetchurl {
        url = "https://github.com/WFHelper/WFHelper/releases/download/v${version}/WFHelper-${version}.AppImage";
        hash = "sha256-04lf525fLcWC9yI6Bw4PZn0MUZNUfKrypvVqfoCvRdM=";
      };
      contents = pkgs.appimageTools.extract { inherit pname version src; };
      # What Electron (Chromium) links or loads at runtime.
      libs = with pkgs; [
        alsa-lib at-spi2-atk at-spi2-core cairo cups dbus expat glib gtk3
        libdrm libgbm libGL libnotify libpulseaudio libxkbcommon mesa nspr
        nss pango stdenv.cc.cc.lib systemd vulkan-loader wayland
        xorg.libX11 xorg.libXcomposite xorg.libXcursor xorg.libXdamage
        xorg.libXext xorg.libXfixes xorg.libXi xorg.libXrandr
        xorg.libXrender xorg.libXScrnSaver xorg.libXtst xorg.libxcb
        xorg.libxshmfence
      ];
    in
    pkgs.stdenv.mkDerivation {
      inherit pname version;
      src = contents;
      nativeBuildInputs = with pkgs; [ autoPatchelfHook makeWrapper ];
      buildInputs = libs;
      dontBuild = true;
      installPhase = ''
        mkdir -p $out/lib $out/bin
        cp -r . $out/lib/wfhelper
        chmod -R u+w $out/lib/wfhelper
        cd $out/lib/wfhelper
        # Old libraries bundled for other distros (nixpkgs provides
        # what's needed), the setuid sandbox helper (Chromium uses user
        # namespaces instead) and native modules for other platforms.
        rm -rf usr/lib chrome-sandbox AppRun
        find resources/app.asar.unpacked/node_modules/koffi/build/koffi \
          -mindepth 1 -maxdepth 1 ! -name linux_x64 -exec rm -rf {} +
        makeWrapper $out/lib/wfhelper/wfhelper $out/bin/wfhelper \
          --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath libs}
        install -Dm644 wfhelper.desktop $out/share/applications/wfhelper.desktop
        substituteInPlace $out/share/applications/wfhelper.desktop \
          --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=wfhelper %U'
        install -Dm644 wfhelper.png $out/share/icons/hicolor/512x512/apps/wfhelper.png
      '';
    };
in
{
  environment.systemPackages = with pkgs; [
    vim
    fastfetch
    wget
    curl
    git
    gh
    unzip
    p7zip
    file
    python3
    dmidecode # RAM/BIOS hardware info -- needs root, hence a system package
    sbctl # Secure Boot keys and status (lanzaboote, see ./boot.nix)
    chromium
    vivaldi
    firefox
    protonhax
    protontricks
    wfhelper # Warframe companion, see above
    # Path of Building / PoB2 -- native Linux runtime, no Wine needed. zstd and
    # aws-lc: nixpkgs' Rust builds now link these crates' system libraries
    # instead of bundled copies, and the nixpkgs package doesn't provide them
    # yet (build fails asking for libzstd, then AWS-LC; 2026-11).
    (rusty-path-of-building.overrideAttrs (old: {
      buildInputs = (old.buildInputs or [ ]) ++ [ zstd aws-lc ];
    }))
    claude-code
    vesktop
    xdg-user-dirs
    gnome-calculator
    loupe # image viewer, default for image/* via ~/.config/mimeapps.list
    vscodium
    libreoffice # office suite
    # Spell checking for LibreOffice: it finds hunspell dictionaries in the
    # system profile, and nixpkgs' LibreOffice ships none of its own.
    hunspell
    hunspellDicts.en_US

    # --- Gaming ---
    mangohud
    lutris
    heroic
    protonup-qt
    wineWow64Packages.stable
    winetricks
    protonplus
    papirus-icon-theme
    orchis-theme
  ];

  programs.firefox.enable = true;

  # --- nix-ld ---
  # Patches the dynamic loader for non-Nix binaries, e.g. compiled wheels
  # (MarkupSafe, etc.) pulled in by pip inside a python venv, which
  # otherwise can't find their libs since NixOS has no /lib64/ld-linux.
  programs.nix-ld.enable = true;

  # --- Flatpak apps (declarative via nix-flatpak) ---
  services.flatpak.packages = [
    "app.zen_browser.zen" # Zen browser (Flatpak since 2026-10; was the zen-browser flake)
    "com.brave.Browser" # Brave (Flatpak since 2026-11: removed from nixpkgs)
    "org.pvermeer.WebAppHub" # web app installer
    "eu.betterbird.Betterbird" #email client
    "com.chatterino.chatterino" #chatterino
    "io.github.radiolamp.mangojuice" #mangojuice
    "com.notesnook.Notesnook" #notesnook
  ];
}
