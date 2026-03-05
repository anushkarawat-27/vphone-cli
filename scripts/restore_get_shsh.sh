#!/bin/bash
# restore_get_shsh.sh — validate connected device vs restore bundle before SHSH fetch.
set -euo pipefail

FORCE=0
for arg in "$@"; do
    [[ "$arg" == "--force" || "$arg" == "-f" ]] && FORCE=1
done

IDEVICERESTORE_BIN="${IDEVICERESTORE:-$(command -v idevicerestore)}"
IDEVICEINFO_BIN="${IDEVICEINFO:-$(command -v ideviceinfo)}"

if [[ -z "${IDEVICERESTORE_BIN:-}" || ! -x "$IDEVICERESTORE_BIN" ]]; then
    echo "ERROR: idevicerestore not found. Run 'make setup_libimobiledevice' first." >&2
    exit 1
fi

if [[ -z "${IDEVICEINFO_BIN:-}" || ! -x "$IDEVICEINFO_BIN" ]]; then
    echo "ERROR: ideviceinfo not found. Run 'make setup_libimobiledevice' first." >&2
    exit 1
fi

shopt -s nullglob
restore_dirs=(./iPhone*_Restore)
shopt -u nullglob

if [[ ${#restore_dirs[@]} -eq 0 ]]; then
    echo "ERROR: No restore directory found matching ./iPhone*_Restore" >&2
    echo "Run 'make fw_prepare' first, or set IPHONE_SOURCE to the correct IPSW." >&2
    exit 1
fi

if [[ ${#restore_dirs[@]} -gt 1 ]]; then
    echo "ERROR: Multiple restore directories found. Keep only one target restore bundle:" >&2
    printf '  %s\n' "${restore_dirs[@]}" >&2
    exit 1
fi

restore_dir="${restore_dirs[0]}"
restore_name="$(basename "$restore_dir")"

IFS='_' read -r restore_product restore_version restore_build _ <<< "$restore_name"

if [[ -z "${restore_product:-}" || -z "${restore_build:-}" ]]; then
    echo "ERROR: Could not parse restore bundle name: $restore_name" >&2
    echo "Expected format like iPhone18,1_26.3_23D127_Restore" >&2
    exit 1
fi

device_product="$("$IDEVICEINFO_BIN" -k ProductType 2>/dev/null || true)"
device_version="$("$IDEVICEINFO_BIN" -k ProductVersion 2>/dev/null || true)"
device_build="$("$IDEVICEINFO_BIN" -k BuildVersion 2>/dev/null || true)"

if [[ -z "${device_product:-}" ]]; then
    echo "ERROR: Could not query connected device ProductType via ideviceinfo." >&2
    echo "Ensure the iPhone is unlocked and trusted, then run 'idevicepair pair' and retry." >&2
    exit 1
fi

if [[ "$device_product" != "$restore_product" || "${device_build:-unknown}" != "$restore_build" ]]; then
    if [[ "$FORCE" -eq 1 ]]; then
        echo "WARNING: Device/restore mismatch — continuing anyway (--force)" >&2
        echo "  Device:  $device_product ${device_version:-unknown} ${device_build:-unknown}" >&2
        echo "  Restore: $restore_product ${restore_version:-unknown} $restore_build" >&2
    else
        echo "ERROR: Device report is different from restore bundle. Refusing to continue." >&2
        echo "  Device:  $device_product ${device_version:-unknown} ${device_build:-unknown}" >&2
        echo "  Restore: $restore_product ${restore_version:-unknown} $restore_build" >&2
        echo "Use an IPSW matching the connected hardware and build, then rerun fw_prepare." >&2
        echo "Or pass --force / -f to bypass this check." >&2
        exit 1
    fi
fi

echo "[*] Device matches restore bundle: $device_product ${device_version:-unknown} ${device_build:-unknown}"
echo "[*] Fetching SHSH with: $restore_name"

"$IDEVICERESTORE_BIN" -e -y "$restore_dir" -t
