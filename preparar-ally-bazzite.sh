#!/usr/bin/env bash
# =============================================================================
#  preparar-ally-bazzite.sh  ·  v1.1 (11-12-2026)
#
#  Deja una ROG Ally (o cualquier equipo con Bazzite/SteamOS) lista para
#  jugar a todo desde el modo juego de Steam:
#
#    [x] Nexus Launcher  · Xbox PC / PC Game Pass instalados en local
#    [x] Greenlight      · Xbox Cloud (xCloud) + remote play de tu Xbox
#    [x] Heroic          · Epic Games, GOG y Amazon Games
#    [x] ProtonPlus      · instala Proton-GE y otras versiones de Proton
#    [ ] GeForce NOW     · app nativa oficial de NVIDIA (streaming)
#    [ ] Moonlight       · streaming desde tu PC (con Sunshine/Apollo)
#    [ ] chiaki-ng       · remote play de PS5/PS4
#    [ ] RetroDECK       · emuladores todo en uno
#
#  Al empezar te deja marcar/desmarcar cada cosa. Lo que instala como
#  Flatpak va en modo usuario (sin sudo) y se añade solo a Steam como
#  «juego no de Steam» para lanzarlo desde el modo juego.
#
#  Nexus Launcher y cada juego que instales en él también aparecen solos
#  en Steam: el script deja instalado «nexus-a-steam» y un temporizador
#  que los añade en cuanto terminan de instalarse.
#
#  USO (en MODO ESCRITORIO, desde Konsole, sin sudo):
#      curl -fsSL https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh | bash
#  o, con el archivo descargado:
#      bash preparar-ally-bazzite.sh            # menú para elegir
#      bash preparar-ally-bazzite.sh --todo     # solo lo recomendado, sin preguntar
#      bash preparar-ally-bazzite.sh --steam    # solo repara la integración con Steam
#
#  Repositorio y documentación: https://github.com/ruvelro/preparar-ally-bazzite
#
#  Se puede ejecutar las veces que quieras: lo que ya está instalado se
#  salta o se actualiza; no toca juegos, partidas ni ajustes.
# =============================================================================
set -euo pipefail
umask 022   # nada de lo que se cree debe ser escribible por otros (Nexus lo exige)

NEXUS_INSTALLER="https://raw.githubusercontent.com/domsvoboda/nexus-launcher/main/scripts/install.sh"
NEXUS_DIR="$HOME/.local/opt/xodus-nexus"
NEXUS_CMD="$HOME/.local/bin/xodus-nexus"
NEXUS_SYNC="$HOME/.local/bin/nexus-a-steam"
SYSTEMD_USER="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
GFN_REPO="https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo"

# id|Etiqueta|recomendado(on/off)|flatpak-id (vacío si no es Flatpak)
CATALOGO=(
  "nexus|Nexus Launcher – Game Pass y Xbox PC en local|on|"
  "greenlight|Greenlight – xCloud y remote play de tu Xbox|on|io.github.unknownskl.greenlight"
  "heroic|Heroic – Epic, GOG y Amazon|on|com.heroicgameslauncher.hgl"
  "protonplus|ProtonPlus – Proton-GE y otras versiones|on|com.vysp3r.ProtonPlus"
  "gfn|GeForce NOW – app oficial de NVIDIA|off|com.nvidia.geforcenow"
  "moonlight|Moonlight – streaming desde tu PC|off|com.moonlight_stream.Moonlight"
  "chiaki|chiaki-ng – remote play de PS5/PS4|off|io.github.streetpea.Chiaki4deck"
  "retrodeck|RetroDECK – emuladores todo en uno|off|net.retrodeck.retrodeck"
)
# Apps que se añaden a Steam como acceso directo (ProtonPlus no: es de escritorio).
A_STEAM=(greenlight heroic gfn moonlight chiaki retrodeck)

ok()   { printf '\033[1;32m  ✔\033[0m %s\n' "$*"; }
step() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*" >&2; }
die()  { printf '\n\033[1;31m  ✘ %s\033[0m\n' "$*" >&2; exit 1; }
hay_fuse2() {  # ¿está libfuse.so.2, necesaria para abrir AppImages?
  compgen -G '/usr/lib64/libfuse.so.2*' >/dev/null || compgen -G '/usr/lib/libfuse.so.2*' >/dev/null \
    || compgen -G '/usr/lib/x86_64-linux-gnu/libfuse.so.2*' >/dev/null \
    || { command -v ldconfig >/dev/null && ldconfig -p 2>/dev/null | grep -q 'libfuse\.so\.2'; }
}

declare -A ELEGIDO=() RESULTADO=()
campo() { local IFS='|' f; read -r -a f <<<"$1"; printf '%s' "${f[$2]:-}"; }
fp_id() { local e; for e in "${CATALOGO[@]}"; do if [[ "$(campo "$e" 0)" == "$1" ]]; then campo "$e" 3; fi; done; return 0; }
etiqueta() { local e; for e in "${CATALOGO[@]}"; do if [[ "$(campo "$e" 0)" == "$1" ]]; then campo "$e" 1; fi; done; return 0; }
fp_instalado() { flatpak info "$1" >/dev/null 2>&1; }


# ------------------------------------------------ Integración Nexus ↔ Steam
nexus_userdata() {  # carpeta de datos de Nexus Launcher (~/.config/Nexus Launcher)
  local base="${XDG_CONFIG_HOME:-$HOME/.config}" f
  if [[ -d "$base/Nexus Launcher" ]]; then printf '%s' "$base/Nexus Launcher"; return 0; fi
  f="$(find "$base" -maxdepth 3 -path '*/shortcuts/launch-game' -print -quit 2>/dev/null || true)"
  [[ -n "$f" ]] && { dirname "$(dirname "$f")"; return 0; }
  return 1
}

# Nexus se niega a tocar carpetas o archivos que otros puedan modificar. En
# Bazzite (base Fedora) la terminal crea las cosas con permisos de grupo, y
# eso basta para que su botón «Add to Steam» falle. Aquí solo se QUITA el
# permiso de escritura a grupo/otros en rutas tuyas; nada más.
arreglar_permisos() {
  local p n=0 ud root
  local -a rutas=("$HOME/.local/share/applications" "$HOME/.local/bin" "$NEXUS_DIR")
  if ud="$(nexus_userdata)"; then
    rutas+=("$ud" "$ud/shortcuts" "$ud/shortcuts/steam" "$ud/shortcuts/icons")
  fi
  for root in "$HOME/.local/share/Steam" "$HOME/.steam/steam"; do
    root="$(readlink -f "$root" 2>/dev/null || true)"
    [[ -d "$root" ]] || continue
    rutas+=("$root" "$root/userdata")
    for p in "$root"/userdata/*/ "$root"/userdata/*/config "$root"/userdata/*/config/grid \
             "$root"/userdata/*/config/shortcuts.vdf; do
      rutas+=("${p%/}")
    done
  done
  for p in "${rutas[@]}"; do
    [[ -e "$p" && ! -L "$p" && -O "$p" ]] || continue
    if [[ -n "$(find "$p" -maxdepth 0 -perm /022 2>/dev/null)" ]]; then
      chmod go-w "$p" && n=$((n + 1))
    fi
  done
  # Señal que usa Steam para aceptar accesos nuevos: debe estar vacía y ser solo tuya.
  local s=/tmp/addnonsteamgamefile
  if [[ -e "$s" && -O "$s" ]]; then
    if [[ -s "$s" || -L "$s" ]]; then rm -f "$s"; n=$((n + 1))
    elif [[ -n "$(find "$s" -maxdepth 0 -perm /022 2>/dev/null)" ]]; then chmod 600 "$s"; n=$((n + 1)); fi
  fi
  if [[ $n -gt 0 ]]; then ok "Permisos corregidos en $n rutas (Nexus las rechazaba)"; else ok "Permisos correctos"; fi
}

instalar_sincronizador() {
  mkdir -p "$(dirname "$NEXUS_SYNC")"
  cat > "$NEXUS_SYNC" <<'NEXUS_A_STEAM'
#!/usr/bin/env bash
# =============================================================================
#  nexus-a-steam · parte de https://github.com/ruvelro/preparar-ally-bazzite
#
#  Añade a Steam, como «juego no de Steam», Nexus Launcher y cada juego que
#  tengas instalado en él. Usa el mismo lanzador que el botón «Add to Steam»
#  de Nexus, así que el juego arranca desde el modo juego con todo lo de
#  SteamOS (gamescope, overlay, mando, rendimiento…).
#
#    nexus-a-steam           añade lo que falte y lo cuenta
#    nexus-a-steam --auto    igual, en silencio (lo usa el temporizador)
#    nexus-a-steam --forzar  reintenta también lo que ya añadió antes
#
#  Necesita Steam abierto. No duplica: si un juego ya está en Steam (también
#  si lo añadiste con el botón de Nexus) lo salta. Si borras un acceso en
#  Steam, no lo vuelve a crear salvo con --forzar.
# =============================================================================
set -uo pipefail
umask 077
AUTO=0; FORZAR=0
for a in "$@"; do case "$a" in --auto) AUTO=1 ;; --forzar) FORZAR=1 ;; esac; done
say() { [[ $AUTO -eq 1 ]] || printf '%s\n' "$*"; }

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/nexus-a-steam"
mkdir -p "$STATE/desktop"

base="${XDG_CONFIG_HOME:-$HOME/.config}"
UD="$base/Nexus Launcher"
if [[ ! -f "$UD/shortcuts/launch-game" ]]; then
  f="$(find "$base" -maxdepth 3 -path '*/shortcuts/launch-game' -print -quit 2>/dev/null)"
  [[ -n "$f" ]] && UD="$(dirname "$(dirname "$f")")"
fi
GAME_ENTRY="$UD/shortcuts/launch-game"
NEXUS_ENTRY="$UD/shortcuts/launch-nexus"
STATE_JSON="$UD/launcher-state.json"

if [[ ! -f "$GAME_ENTRY" || ! -f "$NEXUS_ENTRY" ]]; then
  say "Todavía no hay lanzadores de Nexus: abre Nexus Launcher una vez y vuelve a probar."
  exit 0
fi
if ! pgrep -x steam >/dev/null 2>&1; then
  say "Steam no está abierto: ábrelo y vuelve a probar."
  exit 0
fi
# En modo automático, solo trabaja si la biblioteca de Nexus ha cambiado.
if [[ $AUTO -eq 1 && -f "$STATE/ultimo" && -f "$STATE_JSON" && ! "$STATE_JSON" -nt "$STATE/ultimo" ]]; then
  exit 0
fi

en_steam() {
  local f
  for f in "$HOME"/.local/share/Steam/userdata/*/config/shortcuts.vdf "$HOME"/.steam/steam/userdata/*/config/shortcuts.vdf; do
    [[ -f "$f" ]] && grep -aqF -- "$1" "$f" && return 0
  done
  return 1
}
ya_hecho() { [[ $FORZAR -eq 0 ]] && grep -qxF -- "$1" "$STATE/anadidos" 2>/dev/null; }

# Argumento entre comillas para la línea Exec de un .desktop (igual que Nexus).
darg() {
  local v="$1"
  v="${v//\\/\\\\}"; v="${v//\"/\\\"}"; v="${v//\`/\\\`}"; v="${v//\$/\\\$}"; v="${v//%/%%}"
  v="\"$v\""; v="${v//\\/\\\\}"
  printf '%s' "$v"
}

anadir() {  # $1 clave · $2 nombre · $3 lanzador · $4 argumento · $5 icono
  local clave="$1" nombre="$2" entry="$3" arg="$4" icono="$5" f url
  f="$STATE/desktop/$clave.desktop"
  nombre="$(printf '%s' "$nombre" | tr -d '\000-\037\177' | cut -c1-200)"
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=/bin/sh %s%s\nPath=%s\nIcon=%s\nTerminal=false\nCategories=Game;\n' \
    "$nombre" "$(darg "$entry")" "${arg:+ $arg}" "$(dirname "$entry")" "$icono" > "$f"
  # Mismo protocolo que «Añadir a Steam» de SteamOS: señal vacía + enlace steam://
  rm -f /tmp/addnonsteamgamefile 2>/dev/null
  : > /tmp/addnonsteamgamefile
  url="steam://addnonsteamgame/$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$f")"
  if timeout 20 steam "$url" >/dev/null 2>&1; then
    printf '%s\n' "$clave" >> "$STATE/anadidos"
    say "  ✔ $nombre"
    sleep 3
    return 0
  fi
  say "  ! No he podido añadir $nombre"
  return 1
}

lista=""
if [[ -f "$STATE_JSON" ]]; then
  # Si Nexus está escribiendo el archivo justo ahora, se reintenta en la próxima pasada.
  lista="$(python3 - "$STATE_JSON" <<'PY'
import json, re, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
for g in data.get("games", []):
    gid = str(g.get("id", ""))
    if g.get("installState") == "ready" and re.fullmatch(r"[a-f0-9]{16}", gid):
        title = re.sub(r"[\x00-\x1f\x7f\t]", " ", str(g.get("title") or "")).strip()[:200]
        print(gid + "\t" + (title or "Juego de Nexus Launcher"))
PY
)" 2>/dev/null || { say "Nexus está guardando su biblioteca; vuelve a probar en unos segundos."; exit 0; }
fi

n=0
if ! en_steam "launch-nexus" && ! ya_hecho launcher; then
  anadir launcher "Nexus Launcher" "$NEXUS_ENTRY" "" "$UD/shortcuts/nexus.png" && n=$((n + 1))
fi
while IFS=$'\t' read -r gid titulo; do
  [[ -n "$gid" ]] || continue
  en_steam "$gid" && continue
  ya_hecho "$gid" && continue
  icono="$UD/shortcuts/icons/$gid.png"; [[ -f "$icono" ]] || icono="$UD/shortcuts/nexus.png"
  anadir "$gid" "$titulo" "$GAME_ENTRY" "$gid" "$icono" && n=$((n + 1))
done <<< "$lista"

touch "$STATE/ultimo"
if [[ $n -gt 0 ]]; then
  say "Añadidos a Steam: $n. Están en Biblioteca → No de Steam."
else
  say "Nada nuevo: Nexus Launcher y tus juegos instalados ya están en Steam."
fi
NEXUS_A_STEAM
  chmod 755 "$NEXUS_SYNC"
  ok "Instalado «nexus-a-steam» (añade Nexus y sus juegos a Steam)"

  # Temporizador: cada minuto mira si hay juegos nuevos en Nexus y los añade.
  if command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
    mkdir -p "$SYSTEMD_USER"
    cat > "$SYSTEMD_USER/nexus-a-steam.service" <<'UNIT'
[Unit]
Description=Añade a Steam los juegos instalados en Nexus Launcher

[Service]
Type=oneshot
ExecStart=%h/.local/bin/nexus-a-steam --auto
UNIT
    cat > "$SYSTEMD_USER/nexus-a-steam.timer" <<'UNIT'
[Unit]
Description=Revisa cada minuto si hay juegos nuevos de Nexus Launcher para Steam

[Timer]
OnBootSec=2min
OnUnitActiveSec=1min
AccuracySec=15s

[Install]
WantedBy=timers.target
UNIT
    if systemctl --user daemon-reload && systemctl --user enable --now nexus-a-steam.timer >/dev/null 2>&1; then
      ok "Temporizador activo: los juegos que instales en Nexus aparecerán solos en Steam"
    else
      warn "No he podido activar el temporizador; usa «nexus-a-steam» a mano tras instalar juegos."
    fi
  else
    warn "Sin systemd de usuario: ejecuta «nexus-a-steam» a mano tras instalar juegos."
  fi
}

abrir_steam() {
  if ! pgrep -x steam >/dev/null 2>&1; then
    ok "Abriendo Steam en segundo plano…"
    setsid steam -silent >/dev/null 2>&1 < /dev/null &
    for _ in $(seq 1 45); do pgrep -x steam >/dev/null 2>&1 && break; sleep 1; done
    sleep 15   # margen para que termine de iniciar sesión
  fi
}

# ======================================================== 1. Comprobaciones
step "1 · Comprobando el sistema"

[[ $EUID -ne 0 ]] || die "No lo ejecutes con sudo ni como root. Lánzalo como tu usuario normal."
[[ "$(uname -m)" == "x86_64" ]] || die "Pensado para x86_64 (tu equipo es $(uname -m))."

DESKTOP="${XDG_CURRENT_DESKTOP:-}"
if [[ -z "$DESKTOP" || "${DESKTOP,,}" == *gamescope* ]]; then
  die "Estás en el modo juego. Pasa a modo escritorio (Steam → Apagar → Cambiar a escritorio) y ejecútalo desde Konsole."
fi
ok "Sesión de escritorio: $DESKTOP"

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
  case "${ID:-}${VARIANT_ID:-}${NAME:-}" in
    *bazzite*|*Bazzite*|*steamos*|*SteamOS*) ok "Sistema: ${PRETTY_NAME:-}" ;;
    *) warn "Sistema: ${PRETTY_NAME:-desconocido}. Pensado para Bazzite/SteamOS; sigo igualmente." ;;
  esac
fi

for cmd in curl flatpak sha512sum; do
  command -v "$cmd" >/dev/null || die "Falta '$cmd' en el sistema."
done

if ! curl -fsS --max-time 10 -o /dev/null https://flathub.org; then
  die "Sin conexión a internet (no llego a flathub.org)."
fi
ok "Conexión a internet"

STEAM_NATIVO=0
if command -v steam >/dev/null || [[ -d "$HOME/.local/share/Steam" ]]; then
  STEAM_NATIVO=1; ok "Steam nativo encontrado"
else
  warn "No encuentro el Steam nativo: no podré añadir accesos directos a Steam."
fi

# ======================================================== Modo --steam
if [[ "${1:-}" == "--steam" ]]; then
  step "Reparando la integración de Nexus Launcher con Steam"
  [[ -x "$NEXUS_CMD" ]] || die "Nexus Launcher no está instalado. Ejecuta el script sin --steam."
  arreglar_permisos
  instalar_sincronizador
  if [[ $STEAM_NATIVO -eq 1 ]]; then
    abrir_steam
    "$NEXUS_SYNC" | sed 's/^/  /' || true
  fi
  printf '\n  Vuelve al modo juego: Nexus Launcher y tus juegos estarán en Biblioteca → No de Steam.\n'
  exit 0
fi

# ======================================================== 2. Elegir qué instalar
step "2 · ¿Qué quieres instalar?"

SIN_PREGUNTAR=0
[[ "${1:-}" == "--todo" ]] && SIN_PREGUNTAR=1

elegir_defecto() {
  local e
  for e in "${CATALOGO[@]}"; do
    [[ "$(campo "$e" 2)" == "on" ]] && ELEGIDO[$(campo "$e" 0)]=1
  done
  return 0
}

if [[ $SIN_PREGUNTAR -eq 1 ]]; then
  elegir_defecto
elif command -v kdialog >/dev/null && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
  args=()
  for e in "${CATALOGO[@]}"; do args+=("$(campo "$e" 0)" "$(campo "$e" 1)" "$(campo "$e" 2)"); done
  if sel="$(kdialog --title "Preparar la Ally" --geometry 620x420 \
        --checklist "Marca lo que quieras instalar (lo recomendado ya está marcado):" "${args[@]}")"; then
    for id in $(tr -d '"' <<<"$sel"); do ELEGIDO[$id]=1; done
  else
    die "Cancelado."
  fi
elif { true </dev/tty; } 2>/dev/null; then
  # Lee de /dev/tty para que funcione también con «curl … | bash».
  for e in "${CATALOGO[@]}"; do
    id="$(campo "$e" 0)"; def="$(campo "$e" 2)"
    if [[ "$def" == "on" ]]; then q="[S/n]"; else q="[s/N]"; fi
    read -r -p "  ¿$(campo "$e" 1)? $q " r </dev/tty || r=""
    r="${r,,}"
    if [[ "$def" == "on" && ! "$r" =~ ^n ]] || [[ "$def" == "off" && "$r" =~ ^s ]]; then ELEGIDO[$id]=1; fi
  done
else
  elegir_defecto
fi

[[ ${#ELEGIDO[@]} -gt 0 ]] || die "No has elegido nada."
for e in "${CATALOGO[@]}"; do
  id="$(campo "$e" 0)"; [[ -n "${ELEGIDO[$id]:-}" ]] && ok "$(campo "$e" 1)"
done

# ======================================================== 3. Repositorios
step "3 · Preparando Flathub (modo usuario, sin sudo)"
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
ok "Flathub listo"

# ======================================================== 4. Flatpaks
step "4 · Instalando aplicaciones"

instalar_fp() {  # $1 = id del catálogo
  local id="$1" app; app="$(fp_id "$id")"
  if fp_instalado "$app"; then
    flatpak update --user -y --noninteractive "$app" >/dev/null 2>&1 || true
    ok "$(etiqueta "$id"): ya estaba (actualizado si había versión nueva)"
    RESULTADO[$id]="ok"; return 0
  fi
  if flatpak install --user -y --noninteractive flathub "$app"; then
    ok "$(etiqueta "$id"): instalado"; RESULTADO[$id]="ok"
  else
    warn "$(etiqueta "$id"): no se ha podido instalar"; RESULTADO[$id]="fallo"
  fi
}

# Chrome: Nexus lo usa como plan B del inicio de sesión con passkey.
if [[ -n "${ELEGIDO[nexus]:-}" ]]; then
  if command -v google-chrome-stable >/dev/null || fp_instalado com.google.Chrome; then
    ok "Google Chrome: ya estaba"
  elif flatpak install --user -y --noninteractive flathub com.google.Chrome; then
    ok "Google Chrome: instalado (lo usa Nexus si el login con passkey se atasca)"
  else
    warn "Google Chrome no se ha podido instalar (solo hace falta si el login se atasca)."
  fi
fi

for id in greenlight heroic protonplus moonlight chiaki retrodeck; do
  [[ -n "${ELEGIDO[$id]:-}" ]] && instalar_fp "$id"
done

if [[ -n "${ELEGIDO[gfn]:-}" ]]; then
  if fp_instalado com.nvidia.geforcenow; then
    flatpak update --user -y --noninteractive com.nvidia.geforcenow >/dev/null 2>&1 || true
    ok "GeForce NOW: ya estaba"; RESULTADO[gfn]="ok"
  else
    flatpak remote-add --user --if-not-exists GeForceNOW "$GFN_REPO" || true
    if flatpak install --user -y --noninteractive GeForceNOW com.nvidia.geforcenow; then
      ok "GeForce NOW: instalado (repositorio oficial de NVIDIA)"; RESULTADO[gfn]="ok"
    else
      warn "GeForce NOW: no se ha podido instalar"; RESULTADO[gfn]="fallo"
    fi
  fi
fi

# ======================================================== 5. Nexus Launcher
if [[ -n "${ELEGIDO[nexus]:-}" ]]; then
  step "5 · Nexus Launcher (Game Pass en local)"

  glibc="$(ldd --version 2>/dev/null | head -n1 | grep -oE '[0-9]+\.[0-9]+' | tail -n1 || true)"
  if [[ -n "$glibc" && "$(printf '%s\n2.38\n' "$glibc" | sort -V | head -n1)" != "2.38" ]]; then
    warn "glibc $glibc < 2.38: el runtime de Nexus no funcionará. Actualiza el sistema (ujust update)."
    RESULTADO[nexus]="fallo"
  elif ! hay_fuse2; then
    warn "Falta libfuse.so.2 (necesaria para AppImage). Instálala con:"
    warn "  sudo rpm-ostree install --idempotent fuse-libs   (y reinicia; luego repite el script)"
    RESULTADO[nexus]="fallo"
  elif pgrep -f 'Nexus-Launcher\.AppImage|Xodus-Nexus\.AppImage' >/dev/null 2>&1; then
    warn "Nexus Launcher está abierto: ciérralo y repite el script para instalarlo/actualizarlo."
    RESULTADO[nexus]="fallo"
  else
    # Cartera de contraseñas: Nexus guarda ahí la sesión de Microsoft.
    case "${DESKTOP,,}" in
      *kde*)
        kw=kwriteconfig6; kr=kreadconfig6
        command -v "$kw" >/dev/null || { kw=kwriteconfig5; kr=kreadconfig5; }
        if command -v "$kw" >/dev/null && [[ "$("$kr" --file kwalletrc --group Wallet --key Enabled 2>/dev/null)" == "false" ]]; then
          "$kw" --file kwalletrc --group Wallet --key Enabled true && ok "KWallet activada"
        else
          ok "KWallet activada"
        fi
        if ! ls "$HOME"/.local/share/kwalletd/*.kwl >/dev/null 2>&1; then
          warn "Aún no tienes cartera: Nexus te ofrecerá «Create wallet». Elige «Classic, blowfish"
          warn "encrypted file» y ponle contraseña (no la dejes vacía)."
        fi
        ;;
      *gnome*) ok "GNOME Keyring disponible" ;;
      *) warn "Asegúrate de tener KWallet o GNOME Keyring activos y con contraseña." ;;
    esac

    if [[ -e "$NEXUS_DIR/Nexus-Launcher.AppImage" || -e "$NEXUS_DIR/Xodus-Nexus.AppImage" ]]; then
      modo=--upgrade; ok "Ya estaba instalado: actualizo a la última versión estable"
    else
      modo=--install
    fi
    tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
    if curl -fsSL --retry 3 -o "$tmp/install.sh" "$NEXUS_INSTALLER" \
       && XODUS_NEXUS_SKIP_DEPS=1 bash "$tmp/install.sh" --skip-deps "$modo" \
       && [[ -x "$NEXUS_CMD" ]]; then
      ok "Nexus Launcher instalado (AppImage verificado con SHA-512, en el menú de apps)"
      RESULTADO[nexus]="ok"
      arreglar_permisos
      instalar_sincronizador
    else
      warn "La instalación de Nexus ha fallado; revisa los mensajes de arriba."
      RESULTADO[nexus]="fallo"
    fi
  fi
fi

# ======================================================== 6. Accesos en Steam
step "6 · Añadiendo las apps a Steam (juegos no de Steam)"

desktop_de() {  # ruta del .desktop exportado por un Flatpak
  local d
  for d in "$HOME/.local/share/flatpak/exports/share/applications" /var/lib/flatpak/exports/share/applications; do
    [[ -f "$d/$1.desktop" ]] && { printf '%s' "$d/$1.desktop"; return 0; }
  done
  return 1
}
ya_en_steam() {  # busca el id del Flatpak en los accesos directos existentes
  local f
  for f in "$HOME"/.local/share/Steam/userdata/*/config/shortcuts.vdf; do
    [[ -f "$f" ]] && grep -aq "$1" "$f" && return 0
  done
  return 1
}
anadir_a_steam() {  # $1 = ruta .desktop
  if command -v steamos-add-to-steam >/dev/null; then
    steamos-add-to-steam "$1" >/dev/null 2>&1
  else
    local url; url="steam://addnonsteamgame/$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1")"
    touch /tmp/addnonsteamgamefile
    xdg-open "$url" >/dev/null 2>&1
  fi
}

PENDIENTES=()
for id in "${A_STEAM[@]}"; do
  [[ "${RESULTADO[$id]:-}" == "ok" ]] && PENDIENTES+=("$id")
done

if [[ $STEAM_NATIVO -eq 0 ]]; then
  warn "Sin Steam nativo: añade las apps a mano desde Steam → Añadir un juego."
elif [[ ${#PENDIENTES[@]} -eq 0 && "${RESULTADO[nexus]:-}" != "ok" ]]; then
  ok "Nada que añadir"
else
  abrir_steam
  for id in "${PENDIENTES[@]}"; do
    app="$(fp_id "$id")"
    if ya_en_steam "$app"; then ok "$(etiqueta "$id"): ya estaba en Steam"; continue; fi
    if f="$(desktop_de "$app")" && anadir_a_steam "$f"; then
      ok "$(etiqueta "$id"): añadido a Steam"; sleep 2
    else
      warn "$(etiqueta "$id"): añádelo a mano (Steam → Añadir un juego → Añadir un juego que no es de Steam)"
    fi
  done
  if [[ "${RESULTADO[nexus]:-}" == "ok" && -x "$NEXUS_SYNC" ]]; then
    "$NEXUS_SYNC" | sed 's/^/  /' || true
  fi
fi

# ======================================================== 7. Resumen
step "7 · Resumen"
for e in "${CATALOGO[@]}"; do
  id="$(campo "$e" 0)"; [[ -z "${ELEGIDO[$id]:-}" ]] && continue
  case "${RESULTADO[$id]:-}" in
    ok) ok "$(campo "$e" 1)" ;;
    *)  warn "$(campo "$e" 1): revisar" ;;
  esac
done

if [[ "${RESULTADO[nexus]:-}" == "ok" ]]; then
  setsid "$NEXUS_CMD" >/dev/null 2>&1 < /dev/null &
  cat <<'EOF'

  ── Nexus Launcher se está abriendo. Solo la primera vez: ──────────────
   1. Inicia sesión con tu cuenta de Microsoft (si se atasca en la
      passkey: «Continue in browser»). Crea/desbloquea la cartera si la pide.
   2. Settings → Nexus Runtime → instalar.
   3. Nada más: NO hace falta el botón «Add to Steam». Nexus Launcher y
      cada juego que instales aparecerán solos en Steam en un minuto
      (con Steam abierto; en el modo juego siempre lo está).
      Para forzarlo al momento, en una terminal: nexus-a-steam
      No les fuerces ningún Proton en Steam: usan su propio runtime.
EOF
fi

cat <<'EOF'

  ── Primera vez en cada app (desde el modo juego o el escritorio): ──────
   • Greenlight: inicia sesión con tu cuenta de Microsoft. xCloud necesita
     una suscripción de Game Pass con juego en la nube; el remote play de
     tu Xbox no.
   • Heroic: inicia sesión en Epic/GOG/Amazon y, en sus ajustes, activa
     que añada los juegos a Steam automáticamente.
   • ProtonPlus (escritorio): instala el último GE-Proton para Steam.
   • GeForce NOW: si la ventana no se abre en el escritorio, ejecuta
       flatpak override --user --nosocket=wayland com.nvidia.geforcenow

   Vuelve al modo juego: todo estará en Biblioteca → No de Steam.
   Para actualizar en el futuro, vuelve a ejecutar este script.
EOF
