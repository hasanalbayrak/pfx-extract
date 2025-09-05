#!/usr/bin/env bash
# pfx-extract — Extract .crt, encrypted .key, and decrypted .key from a .pfx
# Works on macOS and Linux (requires openssl).
set -euo pipefail

VERSION="1.1.0"

print_usage() {
  cat <<'EOF'
Usage:
  pfx-extract <path/to/file.pfx> [-o <output_dir>] [-b <basename>] [-y] [--no-chain]

Description:
  Given a PFX/P12 file, exports:
    - <basename>.crt              (certificate)
    - <basename>.key              (encrypted private key)
    - <basename>.key.decrypted    (decrypted private key)
  Optionally exports CA chain as:
    - <basename>.ca-bundle.crt

Options:
  -o <dir>       Output directory (default: current directory)
  -b <basename>  Override output file base name (default: input file name without extension)
  -y             Overwrite existing files without prompting
  --no-chain     Skip extracting CA chain from the PFX
  -h, --help     Show this help and exit
  -v, --version  Show version and exit

Environment variables (optional):
  PFX_PASS       Passphrase for the input PFX (if not set, you will be prompted)
  KEY_PASS       Passphrase to protect the encrypted private key file (.key).
                 If empty, PFX_PASS will be reused.

Examples:
  pfx-extract ~/certs/site.pfx
  PFX_PASS='secret' KEY_PASS='secret2' pfx-extract ./client.pfx -o /etc/ssl/private -b client-prod -y
EOF
}

log()  { printf '[%s] %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$*"; }
err()  { printf 'ERROR: %s\n' "$*" >&2; }
warn() { printf 'WARN: %s\n' "$*" >&2; }

# ---------- Parse args ----------
OUT_DIR="."
BASENAME=""
OVERWRITE="false"
EXTRACT_CHAIN="true"
PFX_PATH=""

# Manual parse to support long options
if [[ $# -eq 0 ]]; then
  print_usage; exit 1
fi

# Collect positional first argument (PFX file) while supporting opts in any order
ARGS=()
while (( "$#" )); do
  case "$1" in
    -o)
      [[ -n "${2-}" ]] || { err "Missing value for -o"; exit 1; }
      OUT_DIR="$2"; shift 2;;
    -b)
      [[ -n "${2-}" ]] || { err "Missing value for -b"; exit 1; }
      BASENAME="$2"; shift 2;;
    -y)
      OVERWRITE="true"; shift;;
    --no-chain)
      EXTRACT_CHAIN="false"; shift;;
    -h|--help)
      print_usage; exit 0;;
    -v|--version)
      echo "pfx-extract ${VERSION}"; exit 0;;
    --) shift; break;;
    -*)
      err "Unknown option: $1"; print_usage; exit 1;;
    *)
      ARGS+=("$1"); shift;;
  esac
done
# Remainder after '--'
if [[ $# -gt 0 ]]; then ARGS+=("$@"); fi

if [[ ${#ARGS[@]} -lt 1 ]]; then
  err "Missing PFX file path."; print_usage; exit 1
fi
PFX_PATH="${ARGS[0]}"

# ---------- Pre-flight checks ----------
if ! command -v openssl >/dev/null 2>&1; then
  err "'openssl' is not installed. On macOS: brew install openssl@3"
  exit 1
fi

if [[ ! -f "$PFX_PATH" ]]; then
  err "PFX file not found: $PFX_PATH"
  exit 1
fi

mkdir -p "$OUT_DIR"

# Output name base
if [[ -z "$BASENAME" ]]; then
  pfx_base="$(basename -- "$PFX_PATH")" 2>/dev/null || pfx_base="$(basename "$PFX_PATH")"
  BASENAME="${pfx_base%.*}"
fi

CRT_FILE="${OUT_DIR%/}/${BASENAME}.crt"
KEY_ENC_FILE="${OUT_DIR%/}/${BASENAME}.key"
KEY_DEC_FILE="${OUT_DIR%/}/${BASENAME}.key.decrypted"
CA_BUNDLE_FILE="${OUT_DIR%/}/${BASENAME}.ca-bundle.crt"

# ---------- Overwrite guard ----------
maybe_exists=()
[[ -e "$CRT_FILE" ]] && maybe_exists+=("$CRT_FILE")
[[ -e "$KEY_ENC_FILE" ]] && maybe_exists+=("$KEY_ENC_FILE")
[[ -e "$KEY_DEC_FILE" ]] && maybe_exists+=("$KEY_DEC_FILE")
if [[ "$EXTRACT_CHAIN" == "true" && -e "$CA_BUNDLE_FILE" ]]; then
  maybe_exists+=("$CA_BUNDLE_FILE")
fi

if [[ "${#maybe_exists[@]}" -gt 0 && "$OVERWRITE" != "true" ]]; then
  warn "The following files already exist and would be overwritten:"
  printf '  - %s\n' "${maybe_exists[@]}"
  read -r -p "Proceed and overwrite? [y/N]: " ans
  case "${ans:-}" in
    y|Y|yes|YES) : ;;
    *) echo "Aborted."; exit 1;;
  esac
fi

# ---------- Secrets (prompts) ----------
: "${PFX_PASS:=}"
: "${KEY_PASS:=}"

if [[ -z "$PFX_PASS" ]]; then
  read -r -s -p "Enter PFX passphrase: " PFX_PASS; echo
fi
if [[ -z "$KEY_PASS" ]]; then
  read -r -s -p "Enter passphrase for encrypted private key (.key) [leave empty to reuse PFX passphrase]: " KEY_PASS; echo
  [[ -z "$KEY_PASS" ]] && KEY_PASS="$PFX_PASS"
fi

# ---------- Work ----------
log "Extracting encrypted private key -> ${KEY_ENC_FILE}"
openssl pkcs12 -in "$PFX_PATH" -nocerts \
  -passin "pass:${PFX_PASS}" \
  -passout "pass:${KEY_PASS}" \
  -out "$KEY_ENC_FILE"

log "Creating decrypted private key -> ${KEY_DEC_FILE}"
openssl rsa -in "$KEY_ENC_FILE" \
  -passin "pass:${KEY_PASS}" \
  -out "$KEY_DEC_FILE"

log "Extracting certificate -> ${CRT_FILE}"
openssl pkcs12 -in "$PFX_PATH" -clcerts -nokeys \
  -passin "pass:${PFX_PASS}" \
  -out "$CRT_FILE"

if [[ "$EXTRACT_CHAIN" == "true" ]]; then
  log "Extracting CA chain (if present) -> ${CA_BUNDLE_FILE}"
  if ! openssl pkcs12 -in "$PFX_PATH" -cacerts -nokeys \
        -passin "pass:${PFX_PASS}" \
        -out "$CA_BUNDLE_FILE" 2>/dev/null; then
    warn "No CA chain found in the PFX (skipping)."
    rm -f "$CA_BUNDLE_FILE" || true
  fi
fi

# ---------- Permissions ----------
chmod 600 "$KEY_ENC_FILE" "$KEY_DEC_FILE" || true
chmod 644 "$CRT_FILE" 2>/dev/null || true
[[ -f "$CA_BUNDLE_FILE" ]] && chmod 644 "$CA_BUNDLE_FILE" 2>/dev/null || true

# ---------- Summary ----------
echo
echo "Done. Generated files:"
printf "  - %s\n" "$CRT_FILE" "$KEY_ENC_FILE" "$KEY_DEC_FILE"
[[ -f "$CA_BUNDLE_FILE" ]] && printf "  - %s (CA chain)\n" "$CA_BUNDLE_FILE"
echo
echo "Tip:"
echo "  Some servers expect a full chain file. If a CA bundle was created, you can build it as:"
echo "    cat \"${CRT_FILE}\" \"${CA_BUNDLE_FILE}\" > \"${OUT_DIR%/}/${BASENAME}.fullchain.crt\""