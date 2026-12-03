#!/bin/bash
# Richtet den Autodarts-Wyse (Q4OS/Debian 13, KDE Plasma Wayland) als aufgeräumten Kiosk ein.
# Läuft als Kiosk-Benutzer mit sudo. Kann mehrfach laufen (idempotent).
#   git clone <repo> && bash autodarts-kiosk/kiosk-setup.sh
# Erwartet: autodarts.service, ~/darts-hub, Chromium-Profil mit Autodarts-Login sind schon da.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
export DEBIAN_FRONTEND=noninteractive
APT="sudo -E apt-get -y -o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-confdef"
log() { printf '\n=== %s\n' "$*"; }
installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"; }
# Auch per SSH die laufende Plasma-Sitzung ansprechen (gsettings, qdbus)
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"

# ---------------------------------------------------------------- System (root)
log "Pakete: Bildschirmtastatur Maliit (+ gsettings zum Einstellen)"
$APT install maliit-keyboard libglib2.0-bin

log "Pakete: Unnötiges entfernen"
PURGE=(
  # Trinity-Reste vom früheren Q4OS-Desktop
  tdebase-trinity-bin tdelibs14-trinity tdelibs-data-trinity twin-trinity tdesudo-trinity
  sudo-trinity network-manager-tde tde-style-q4oststyle02-trinity libarts1c2a-trinity libartsc0-trinity
  # alte Bildschirmtastaturen (ersetzt durch Maliit)
  matchbox-keyboard onboard onboard-common onboard-data
  # Dienste ohne Nutzen am Dart-Kiosk (drkonqi bleibt, plasma-workspace braucht es -> unten stummgeschaltet)
  kdeconnect plasma-discover plasma-discover-notifier xwaylandvideobridge
  cups cups-browsed cups-daemon cups-client cups-bsd bluez-cups printer-driver-all
  bluez bluez-obexd bluez-firmware
)
TO_PURGE=()
for p in "${PURGE[@]}"; do installed "$p" && TO_PURGE+=("$p"); done
if [ ${#TO_PURGE[@]} -gt 0 ]; then $APT purge "${TO_PURGE[@]}"; fi
# Chromium-Sandbox und Hardware-Namenslisten (lsusb) nicht als "verwaist" wegräumen lassen
for p in chromium-sandbox hwdata; do installed "$p" && sudo apt-mark manual "$p" >/dev/null; done
$APT autoremove --purge
sudo apt-get clean
# Reste, die dpkg beim Entfernen liegen lässt
sudo rm -rf /opt/trinity /usr/share/hplip /etc/cups

log "Boot: GRUB ohne Menü, leiser Start"
sudo sed -i -E 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=0/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=hidden/' /etc/default/grub
sudo sed -i -E 's/systemd\.show_status=1/systemd.show_status=false rd.udev.log_level=3 vt.global_cursor_default=0/' /etc/default/grub
sudo update-grub

log "Journal dauerhaft speichern (max. 100 MB)"
sudo mkdir -p /var/log/journal /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nSystemMaxUse=100M\n' | sudo tee /etc/systemd/journald.conf.d/50-autodarts.conf >/dev/null
sudo systemctl restart systemd-journald

# ---------------------------------------------------------------- Sitzung (Benutzer)
log "Kiosk-Starter"
install -Dm755 "$HERE/autodarts-kiosk" "$HOME/.local/bin/autodarts-kiosk"
mkdir -p "$HOME/.config/autodarts-kiosk"
if [ ! -s "$HOME/.config/autodarts-kiosk/url" ]; then
  # Board-URL aus der bisherigen Chromium-Startseite übernehmen
  python3 - <<'EOF'
import json, os
p = os.path.expanduser("~/.config/chromium/Default/Preferences")
url = "https://play.autodarts.io"
try:
    urls = json.load(open(p)).get("session", {}).get("startup_urls") or []
    url = next((u for u in urls if "autodarts" in u), url)
except Exception:
    pass
open(os.path.expanduser("~/.config/autodarts-kiosk/url"), "w").write(url + "\n")
EOF
fi

log "Autostart aufräumen"
AS="$HOME/.config/autostart"
mkdir -p "$AS"
rm -f "$AS/chromium.desktop" "$AS/onboard.desktop"
cat > "$AS/autodarts-kiosk.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Autodarts Kiosk
Exec=$HOME/.local/bin/autodarts-kiosk
X-KDE-autostart-phase=2
EOF
cat > "$AS/darts-hub.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Darts-hub
Exec=$HOME/darts-hub/darts-hub
Path=$HOME/darts-hub
Terminal=false
X-GNOME-Autostart-Delay=5
EOF
# System-Autostarts, die hier nichts bringen, für diesen Benutzer abschalten
for f in geoclue-demo-agent baloo_file org.kde.kdeconnect.daemon org.kde.xwaylandvideobridge; do
  printf '[Desktop Entry]\nHidden=true\n' > "$AS/$f.desktop"
done
rm -f "$HOME/Schreibtisch/darts-hub.desktop"

log "Plasma: keine Sitzungswiederherstellung, kein Startbildschirm, keine Sperre, keine Popups"
kw() { kwriteconfig6 "$@"; }
kw --file ksmserverrc --group General --key loginMode emptySession
kw --file ksplashrc --group KSplash --key Engine none
kw --file ksplashrc --group KSplash --key Theme None
kw --file kscreenlockerrc --group Daemon --key Autolock false
kw --file kscreenlockerrc --group Daemon --key LockOnResume false
kw --file kscreenlockerrc --group Daemon --key Timeout 0
kw --file powerdevilrc --group AC --group Display --key DimDisplayWhenIdle false
kw --file powerdevilrc --group AC --group Display --key TurnOffDisplayWhenIdle false
kw --file powerdevilrc --group AC --group SuspendAndShutdown --key AutoSuspendAction 0
kw --file powerdevilrc --group AC --group SuspendAndShutdown --key PowerButtonAction 8   # Power-Knopf = herunterfahren
kw --file baloofilerc --group "Basic Settings" --key Indexing-Enabled false
kw --file plasmanotifyrc --group DoNotDisturb --key Until "2099,1,1,0,0,0"
kw --file plasmanotifyrc --group DoNotDisturb --key WhenScreensMirrored false
# Absturzmeldungen (DrKonqi) nicht über dem Spiel aufpoppen lassen
systemctl --user mask --now drkonqi-coredump-pickup.service drkonqi-coredump-launcher.socket \
  drkonqi-sentry-postman.path drkonqi-sentry-postman.timer >/dev/null 2>&1 || true

log "Bildschirmtastatur: Maliit, Deutsch, dunkel"
kw --file kwinrc --group Wayland --key InputMethod /usr/share/applications/com.github.maliit.keyboard.desktop
kw --file kwinrc --group Wayland --key VirtualKeyboardEnabled true
gsettings set org.maliit.keyboard.maliit enabled-languages "['de']" || true
gsettings set org.maliit.keyboard.maliit active-language 'de' || true
gsettings set org.maliit.keyboard.maliit theme 'BreezeDark' || true

log "Fensterregel: Darts-hub startet minimiert im Hintergrund"
kw --file kwinrulesrc --group darts-hub --key Description "Darts-hub im Hintergrund"
kw --file kwinrulesrc --group darts-hub --key wmclass darts-hub
kw --file kwinrulesrc --group darts-hub --key wmclassmatch 1
kw --file kwinrulesrc --group darts-hub --key minimize true
kw --file kwinrulesrc --group darts-hub --key minimizerule 3
kw --file kwinrulesrc --group General --key count 1
kw --file kwinrulesrc --group General --key rules darts-hub

log "KWin-Skript: Chromium nach der Bildschirmtastatur wieder ins Vollbild"
rm -rf "$HOME/.local/share/kwin/scripts/autodarts-kiosk"
mkdir -p "$HOME/.local/share/kwin/scripts"
cp -r "$HERE/kwin-autodarts-kiosk" "$HOME/.local/share/kwin/scripts/autodarts-kiosk"
kw --file kwinrc --group Plugins --key autodarts-kioskEnabled true
qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true

log "Hintergrund schwarz"
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
  desktops().forEach(function (d) {
    d.wallpaperPlugin = "org.kde.color";
    d.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];
    d.writeConfig("Color", "0,0,0");
  });' || true

log "Home aufräumen (Altlasten früherer Desktops, Caches)"
rm -rf "$HOME/.cachekde" "$HOME/.trinity" "$HOME/.trinitykde" "$HOME/.configtde" "$HOME/.configlxqt" \
       "$HOME"/.DCOPserver_* "$HOME/.gconf" "$HOME/logs" "$HOME"/rustdesk-*.deb

log "Fertig. Neustart nötig, damit alles greift."
