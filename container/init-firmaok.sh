#!/usr/bin/env bash

set -euo pipefail

ARCHIVE_URL="${FIRMAOK_ARCHIVE_URL:-https://postecert.poste.it/firma/download/firmaoksetup/firmaOK_Linux.tar.gz}"
# FIRMAOK_FORCE_UPDATE=1 riscarica l'archivio anche se firmaOK e' gia' installato.
FORCE_UPDATE="${FIRMAOK_FORCE_UPDATE:-0}"
# FIRMAOK_SHA256 (opzionale) verifica l'archivio scaricato prima di estrarlo.
EXPECTED_SHA256="${FIRMAOK_SHA256:-}"
APP_DIR="${HOME}/.local/opt/firmaOK"
BIN_DIR="${HOME}/.local/bin"
ICON_DIR="${HOME}/.local/share/icons/hicolor/256x256/apps"
APPLICATIONS_DIR="${HOME}/.local/share/applications"
LAUNCHER_PATH="${APP_DIR}/launcher_linux.com"
ICON_SOURCE_PATH="${APP_DIR}/System/Commons/links/icon.png"
CONTAINER_NAME="${FIRMAOK_CONTAINER_NAME:-firmaok-toolbox}"
CONTAINER_BACKEND="${FIRMAOK_CONTAINER_BACKEND:-toolbox}"
WRAPPER_PATH="${BIN_DIR}/firmaOK"
FIRMAOK_XDG_CONFIG_DIR="${APP_DIR}/.xdg-config"
# Generato dalle versioni precedenti: puntava ad applicazioni non presenti nel container.
LEGACY_MIMEAPPS_PATH="${FIRMAOK_XDG_CONFIG_DIR}/mimeapps.list"

desktop_exec_for_backend() {
  case "${CONTAINER_BACKEND}" in
    toolbox)
      printf 'toolbox run -c %s %s\n' "${CONTAINER_NAME}" "${WRAPPER_PATH}"
      ;;
    distrobox)
      printf 'distrobox enter -n %s -- %s\n' "${CONTAINER_NAME}" "${WRAPPER_PATH}"
      ;;
    *)
      printf 'Unsupported backend: %s\n' "${CONTAINER_BACKEND}" >&2
      exit 1
      ;;
  esac
}

DESKTOP_EXEC="$(desktop_exec_for_backend)"

mkdir -p "${APP_DIR}" "${BIN_DIR}" "${ICON_DIR}" "${APPLICATIONS_DIR}" "${FIRMAOK_XDG_CONFIG_DIR}"

needs_download() {
  [[ "${FORCE_UPDATE}" == "1" ]] && return 0
  [[ ! -x "${LAUNCHER_PATH}" || ! -f "${ICON_SOURCE_PATH}" ]] && return 0
  # Launcher patchato a mano dalle prime versioni del progetto: va ripristinato.
  grep -q 'ulimit -c 0' "${LAUNCHER_PATH}" 2>/dev/null && return 0
  return 1
}

download_and_extract() {
  local tmp_dir archive actual_sha256

  tmp_dir="$(mktemp -d)"
  # shellcheck disable=SC2064 # tmp_dir va espanso subito
  trap "rm -rf '${tmp_dir}'" EXIT
  archive="${tmp_dir}/firmaOK_Linux.tar.gz"

  wget --show-progress --progress=bar:force:noscroll -O "${archive}" "${ARCHIVE_URL}"

  actual_sha256="$(sha256sum "${archive}")"
  actual_sha256="${actual_sha256%% *}"
  if [[ -n "${EXPECTED_SHA256}" ]]; then
    if [[ "${actual_sha256}" != "${EXPECTED_SHA256,,}" ]]; then
      printf 'Checksum non valido per %s\n  atteso:  %s\n  ottenuto: %s\n' \
        "${ARCHIVE_URL}" "${EXPECTED_SHA256}" "${actual_sha256}" >&2
      exit 1
    fi
    printf 'Checksum SHA-256 verificato\n'
  else
    printf 'SHA-256 archivio: %s (imposta FIRMAOK_SHA256 per verificarlo)\n' "${actual_sha256}"
  fi

  if ! tar tzf "${archive}" >/dev/null; then
    printf 'Archivio non valido: %s\n' "${ARCHIVE_URL}" >&2
    exit 1
  fi

  # Estrazione sopra l'installazione esistente: .xdg-config e dati utente restano.
  tar xzf "${archive}" -C "${APP_DIR}"
}

if needs_download; then
  download_and_extract
fi

rm -f "${LEGACY_MIMEAPPS_PATH}"

rm -f "${WRAPPER_PATH}"
cat >"${WRAPPER_PATH}" <<EOF
#!/usr/bin/env bash
set -euo pipefail
ulimit -c 0
export XDG_CONFIG_HOME="${FIRMAOK_XDG_CONFIG_DIR}"  # isola la config Qt di firmaOK da ~/.config
exec "${LAUNCHER_PATH}" "\$@"
EOF
chmod +x "${WRAPPER_PATH}"
ln -sfn "${ICON_SOURCE_PATH}" "${ICON_DIR}/firmaok.png"

cat >"${APPLICATIONS_DIR}/firmaOk.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=firmaOK
Exec=${DESKTOP_EXEC}
Icon=${ICON_DIR}/firmaok.png
Categories=Utility;
Terminal=false
StartupWMClass=kickstart.exe
EOF

printf 'firmaOK initialized in %s\n' "${APP_DIR}"
