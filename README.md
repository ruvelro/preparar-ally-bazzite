# preparar-ally-bazzite

Un solo comando para dejar una **ROG Ally** (o cualquier PC, portátil o consola portátil con **Bazzite** o **SteamOS**) lista para jugar desde el modo juego de Steam a todo lo que no viene de serie:

- **Xbox PC y PC Game Pass instalados en local**, sin Windows, con [Nexus Launcher](https://github.com/domsvoboda/nexus-launcher).
- **Xbox Cloud Gaming (xCloud)** y **remote play de tu Xbox**, con [Greenlight](https://github.com/unknownskl/greenlight).
- **Epic Games, GOG y Amazon Games**, con [Heroic](https://heroicgameslauncher.com/).
- **Proton-GE** y otras versiones de Proton, con [ProtonPlus](https://github.com/Vysp3r/ProtonPlus).
- Opcional: **GeForce NOW**, **Moonlight**, **chiaki-ng** (PS5/PS4) y **RetroDECK**.

Todo se instala sin `sudo` y se añade automáticamente a Steam como «juego no de Steam», para lanzarlo desde el modo juego. **Los juegos que instales después en Nexus Launcher también aparecen solos en Steam**, sin tocar nada.

---

## Instalación rápida

1. Pasa a **modo escritorio**: botón Steam → **Apagar** → **Cambiar a escritorio**.
2. Abre **Konsole** y pega:

```bash
curl -fsSL https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh | bash
```

3. Marca lo que quieras en la ventana que aparece (lo recomendado ya viene marcado) y acepta.

¿Sin preguntas, solo lo recomendado?

```bash
curl -fsSL https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh | bash -s -- --todo
```

¿Ya lo tienes instalado y Nexus Launcher o sus juegos no aparecen en Steam? Repara solo eso (no hace falta cerrar Nexus):

```bash
curl -fsSL https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh | bash -s -- --steam
```

¿Prefieres revisar el script antes de ejecutarlo? (recomendable con cualquier `curl | bash`):

```bash
curl -fsSLO https://raw.githubusercontent.com/ruvelro/preparar-ally-bazzite/main/preparar-ally-bazzite.sh
less preparar-ally-bazzite.sh
bash preparar-ally-bazzite.sh
```

> No lo ejecutes con `sudo`. El script se niega a funcionar como root.

---

## Qué instala

| Opción | Para qué sirve | Por defecto | Cómo se instala | Acceso en Steam |
|---|---|:---:|---|:---:|
| **Nexus Launcher** | Descargar y jugar en local juegos de Xbox PC y PC Game Pass | ✅ | Instalador oficial del proyecto (AppImage verificado con SHA-512) | ✅ automático, y también cada juego que instales |
| **Greenlight** | Jugar por xCloud y por streaming desde tu Xbox | ✅ | Flatpak (Flathub) | ✅ automático |
| **Heroic** | Epic Games Store, GOG y Amazon Games | ✅ | Flatpak (Flathub) | ✅ automático |
| **ProtonPlus** | Instalar Proton-GE y otras versiones de Proton para Steam | ✅ | Flatpak (Flathub) | — (es de escritorio) |
| **GeForce NOW** | Streaming de juegos desde los servidores de NVIDIA | ⬜ | Flatpak (repositorio oficial de NVIDIA) | ✅ automático |
| **Moonlight** | Streaming desde tu propio PC con Sunshine/Apollo | ⬜ | Flatpak (Flathub) | ✅ automático |
| **chiaki-ng** | Remote play de PS5 y PS4 | ⬜ | Flatpak (Flathub) | ✅ automático |
| **RetroDECK** | Emuladores todo en uno | ⬜ | Flatpak (Flathub) | ✅ automático |

Si eliges Nexus Launcher, también instala **Google Chrome** (Flatpak): Nexus lo usa como alternativa si el inicio de sesión de Microsoft se queda atascado en la passkey.

### Lo que no instala (y por qué)

- **Lutris**: ya viene en Bazzite. Sirve para EA App, Ubisoft Connect, Battle.net y similares.
- **Plugins de Decky Loader**: no se pueden instalar por script. Instálalos desde la tienda de Decky en el modo juego.
- **Paquetes del sistema**: Bazzite y SteamOS son inmutables; el script no toca el sistema (salvo avisarte si faltara FUSE, ver más abajo).

---

## Qué hace, paso a paso

1. **Comprueba el sistema**: que no seas root, que estés en modo escritorio, x86_64, conexión a internet y Steam nativo.
2. **Te deja elegir** qué instalar: ventana con casillas (`kdialog`) o, si no hay entorno gráfico, preguntas en la terminal.
3. **Prepara Flathub** en modo usuario.
4. **Instala las aplicaciones** elegidas como Flatpak de usuario. Si ya estaban, las actualiza.
5. **Nexus Launcher**:
   - comprueba glibc ≥ 2.38 y FUSE 2 (necesario para AppImage);
   - activa la cartera de KDE (KWallet), donde Nexus guarda tu sesión;
   - descarga y ejecuta el [instalador oficial](https://github.com/domsvoboda/nexus-launcher/blob/main/scripts/install.sh) con `--skip-deps`, que deja el AppImage en `~/.local/opt/xodus-nexus`, verificado con SHA-512, con icono y entrada en el menú. Si ya estaba instalado, lo actualiza.
   - corrige permisos que hacen fallar el botón «Add to Steam» de Nexus (ver más abajo);
   - instala `nexus-a-steam` y su temporizador.
6. **Añade a Steam** cada app (si Steam no está abierto, lo abre en segundo plano), además de Nexus Launcher y los juegos que ya tengas instalados en él. Usa el mismo mecanismo que «Añadir a Steam» de SteamOS y evita duplicados.
7. **Resumen** con lo que ha ido bien y lo que hay que revisar, y abre Nexus Launcher si lo elegiste.

Se puede ejecutar todas las veces que quieras: lo que ya está instalado se salta o se actualiza. No toca juegos, partidas, ajustes ni credenciales.

---

## Nexus Launcher y sus juegos en Steam (automático)

Nexus Launcher trae un botón **Add to Steam**, pero es muy estricto con los permisos: se niega a escribir si alguna carpeta de Steam o de aplicaciones puede ser modificada por otros usuarios. En Bazzite (base Fedora), lo que se crea desde la terminal sale con permiso de escritura para el grupo, así que el botón puede no hacer nada o fallar.

El script lo resuelve de dos formas:

1. **Corrige esos permisos**: solo quita el permiso de escritura a grupo/otros en carpetas y archivos tuyos (Steam, `~/.local/share/applications`, datos de Nexus). Con eso el botón de Nexus vuelve a funcionar.
2. **No depende del botón**: instala `~/.local/bin/nexus-a-steam`, que añade a Steam Nexus Launcher y cada juego instalado con **el mismo lanzador que usaría el botón**. Un temporizador de systemd (`nexus-a-steam.timer`) lo ejecuta cada minuto y solo actúa si la biblioteca de Nexus ha cambiado.

Resultado: instalas un juego en Nexus y, al minuto, está en **Biblioteca → No de Steam**. Al lanzarlo desde Steam arranca con todo lo de SteamOS: gamescope, overlay, mando, límites de FPS y TDP del menú rápido.

```bash
nexus-a-steam            # añadir ahora lo que falte (Steam tiene que estar abierto)
nexus-a-steam --forzar   # volver a añadir algo que borraste de Steam
systemctl --user status nexus-a-steam.timer    # ver el temporizador
systemctl --user disable --now nexus-a-steam.timer   # desactivarlo
```

No crea duplicados: si un juego ya está en Steam (aunque lo añadieras con el botón de Nexus), lo salta. Si borras un acceso de Steam, no lo vuelve a crear salvo con `--forzar`.

## Después de instalar (solo la primera vez)

### Nexus Launcher (Game Pass en local)

1. Inicia sesión con tu cuenta de Microsoft. Si se atasca en la passkey, pulsa **Continue in browser** (abre Chrome).
2. Si te pide crear la cartera (**Create wallet**), elige **Classic, blowfish encrypted file** y ponle contraseña (no la dejes vacía).
3. **Settings → Nexus Runtime → instalar.**
4. Ya está. No hace falta pulsar **Add to Steam**: Nexus Launcher y cada juego que instales aparecerán solos en Steam en un minuto (para forzarlo: `nexus-a-steam`).

No fuerces ningún Proton en las propiedades de Steam de esos accesos: los juegos usan el runtime de Nexus.

Antes de descargar juegos grandes, consulta la [lista de compatibilidad](https://github.com/domsvoboda/nexus-launcher/wiki/Compatibility).

### El resto

- **Greenlight**: inicia sesión con tu cuenta de Microsoft. xCloud necesita una suscripción de Game Pass con juego en la nube; el remote play de tu propia Xbox, no.
- **Heroic**: inicia sesión en Epic, GOG o Amazon y activa en sus ajustes que añada los juegos a Steam automáticamente.
- **ProtonPlus** (modo escritorio): instala el último GE-Proton para Steam. Luego, en cada juego que lo necesite: Propiedades → Compatibilidad → GE-Proton.
- **GeForce NOW**: inicia sesión con tu cuenta de NVIDIA.

Vuelve al modo juego: todo estará en **Biblioteca → No de Steam**.

---

## Actualizar

Vuelve a ejecutar el mismo comando. Además:

- Nexus Launcher actualiza el launcher, el backend y los runtimes desde **Settings**.
- Los Flatpak se actualizan con las actualizaciones normales de Bazzite o con `flatpak update --user`.

## Desinstalar

```bash
# Nexus Launcher (conserva juegos, partidas y ajustes)
curl -fsSL https://raw.githubusercontent.com/domsvoboda/nexus-launcher/main/scripts/uninstall.sh | bash

# Sincronización con Steam
systemctl --user disable --now nexus-a-steam.timer
rm -f ~/.local/bin/nexus-a-steam ~/.config/systemd/user/nexus-a-steam.{service,timer}
rm -rf ~/.local/state/nexus-a-steam

# Cualquiera de las apps Flatpak (ejemplo con Greenlight)
flatpak uninstall --user io.github.unknownskl.greenlight
```

Los accesos de Steam se borran desde la propia biblioteca de Steam (clic derecho → Administrar → Eliminar de la biblioteca).

---

## Requisitos

- Bazzite o SteamOS (en otras distribuciones funciona, pero no está pensado para ellas).
- x86_64.
- Steam **nativo** (no el Flatpak): Nexus todavía no es compatible con el Steam de Flatpak.
- Para Nexus: glibc 2.38 o superior y FUSE 2 (Bazzite y SteamOS actuales lo cumplen).
- Conexión a internet.

## Problemas frecuentes

| Problema | Solución |
|---|---|
| «Estás en el modo juego» | Ejecuta el script en modo escritorio, desde Konsole. |
| «Falta libfuse.so.2» | `sudo rpm-ostree install --idempotent fuse-libs`, reinicia y vuelve a ejecutar el script. |
| Nexus Launcher o sus juegos no aparecen en Steam | Ejecuta el comando con `--steam` (arriba) o `nexus-a-steam` con Steam abierto. Los juegos aparecen cuando terminan de instalarse, no durante la descarga. |
| Una app no aparece en Steam | Reinicia Steam o vuelve al modo juego. Si sigue sin estar: Steam → Añadir un juego → Añadir un juego que no es de Steam. |
| El botón «Add to Steam» de Nexus falla | No hace falta usarlo. Si quieres, ejecuta con `--steam` para corregir los permisos que lo bloquean. |
| Nexus no guarda la sesión | Revisa que KWallet esté activada (Preferencias del sistema → KDE Wallet) y que la cartera tenga contraseña. |
| El script dice que Nexus está abierto | Para instalar o actualizar Nexus, ciérralo (y sus juegos). Para la integración con Steam no hace falta: usa `--steam`. |
| GeForce NOW no abre ventana en el escritorio | `flatpak override --user --nosocket=wayland com.nvidia.geforcenow` |
| Un juego de Game Pass no arranca | Consulta la [lista de compatibilidad](https://github.com/domsvoboda/nexus-launcher/wiki/Compatibility) y prueba otro runtime en los ajustes del juego dentro de Nexus. Los juegos UWP antiguos y los que usan anti-cheat de kernel no funcionan. |

Para errores de Nexus: **Settings → Nexus backend → Open backend diagnostic log**.

---

## Avisos importantes

- **Nexus Launcher es un proyecto extraoficial**, sin relación con Microsoft. Puede dejar de funcionar si Microsoft cambia sus servicios, y su compatibilidad varía de un juego a otro. Úsalo bajo tu responsabilidad.
- El soporte de Nexus para consolas portátiles se considera experimental.
- Este script solo instala y configura software de terceros; cada aplicación tiene su propia licencia y sus propias condiciones.
- Probado en simulación; si algo falla en tu equipo, abre un [issue](https://github.com/ruvelro/preparar-ally-bazzite/issues) con la salida de la terminal.

## Créditos

- [Nexus Launcher](https://github.com/domsvoboda/nexus-launcher), de domsvoboda, sobre [Xodus](https://github.com/xodus-gaming).
- [Greenlight](https://github.com/unknownskl/greenlight), de UnknownSKL.
- [Heroic Games Launcher](https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher).
- [ProtonPlus](https://github.com/Vysp3r/ProtonPlus), [Moonlight](https://moonlight-stream.org/), [chiaki-ng](https://github.com/streetpea/chiaki-ng), [RetroDECK](https://retrodeck.net/) y [GeForce NOW](https://www.nvidia.com/geforce-now/).
- [Bazzite](https://bazzite.gg/), de Universal Blue.

## Licencia

[MIT](LICENSE) © 2026 Rubén Velasco
