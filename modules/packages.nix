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
  # needs Overwolf in the game's Proton prefix. Not in nixpkgs; wrapped
  # like nixpkgs wraps other AppImages. Its built-in updater can't replace a
  # store path: to update, bump version and hash here.
  wfhelper =
    let
      pname = "wfhelper";
      version = "2.1.1";
      src = pkgs.fetchurl {
        url = "https://github.com/WFHelper/WFHelper/releases/download/v${version}/WFHelper-${version}.AppImage";
        hash = "sha256-04lf525fLcWC9yI6Bw4PZn0MUZNUfKrypvVqfoCvRdM=";
      };
      contents = pkgs.appimageTools.extract { inherit pname version src; };
    in
    pkgs.appimageTools.wrapType2 {
      inherit pname version src;
      extraInstallCommands = ''
        install -Dm644 ${contents}/wfhelper.desktop $out/share/applications/wfhelper.desktop
        substituteInPlace $out/share/applications/wfhelper.desktop \
          --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=wfhelper %U'
        install -Dm644 ${contents}/wfhelper.png $out/share/icons/hicolor/512x512/apps/wfhelper.png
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
