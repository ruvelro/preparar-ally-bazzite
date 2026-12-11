#!/usr/bin/env bash
# =============================================================================
#  preparar-ally-bazzite.sh  ·  v1.0 (11-12-2026)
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
#  USO (en MODO ESCRITORIO, desde Konsole, sin sudo):
#      curl -fsSL https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh | bash
#  o, con el archivo descargado:
#      bash preparar-ally-bazzite.sh            # menú para elegir
#      bash preparar-ally-bazzite.sh --todo     # solo lo recomendado, sin preguntar
#
#  Repositorio y documentación: https://github.com/ruvelro/preparar-ally-bazzite
#
#  Se puede ejecutar las veces que quieras: lo que ya está instalado se
#  salta o se actualiza; no toca juegos, partidas ni ajustes.
# =============================================================================
set -euo pipefail

NEXUS_INSTALLER="https://raw.githubusercontent.com/domsvoboda/nexus-launcher/main/scripts/install.sh"
NEXUS_DIR="$HOME/.local/opt/xodus-nexus"
NEXUS_CMD="$HOME/.local/bin/xodus-nexus"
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
elif [[ ${#PENDIENTES[@]} -eq 0 ]]; then
  ok "Nada que añadir"
else
  if ! pgrep -x steam >/dev/null 2>&1; then
    ok "Abriendo Steam en segundo plano…"
    setsid steam -silent >/dev/null 2>&1 < /dev/null &
    for _ in $(seq 1 45); do pgrep -x steam >/dev/null 2>&1 && break; sleep 1; done
    sleep 15   # margen para que termine de iniciar sesión
  fi
  for id in "${PENDIENTES[@]}"; do
    app="$(fp_id "$id")"
    if ya_en_steam "$app"; then ok "$(etiqueta "$id"): ya estaba en Steam"; continue; fi
    if f="$(desktop_de "$app")" && anadir_a_steam "$f"; then
      ok "$(etiqueta "$id"): añadido a Steam"; sleep 2
    else
      warn "$(etiqueta "$id"): añádelo a mano (Steam → Añadir un juego → Añadir un juego que no es de Steam)"
    fi
  done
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
   3. Settings → «Add Nexus Launcher to Steam».
   4. En cada juego que instales: menú del juego → «Add to Steam».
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
