#!/usr/bin/env bash
set -euo pipefail

# Official Anthropic Claude Desktop APT repository details
REPO_BASE="https://downloads.claude.ai/claude-desktop/apt/stable"
KEY_URL="https://downloads.claude.ai/claude-desktop/key.asc"
EXPECTED_FPR="31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE"
PKG_NAME="claude-desktop"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SPEC_FILE="${REPO_ROOT}/claude-desktop.spec"

ARCH="$(uname -m)"
OUT_DIR="${REPO_ROOT}/dist"
RELEASE="1"
CHECK_ONLY=0
WORK_DIR=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  --arch ARCH      Target RPM architecture: x86_64 or aarch64 (default: ${ARCH})
  --out-dir DIR    Output directory for built .rpm files (default: ${OUT_DIR})
  --release NUM    RPM release number (default: ${RELEASE})
  --check-only     Only fetch and print the latest upstream version
  -h, --help       Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch)
            ARCH="$2"
            shift 2
            ;;
        --out-dir)
            OUT_DIR="$2"
            shift 2
            ;;
        --release)
            RELEASE="$2"
            shift 2
            ;;
        --check-only)
            CHECK_ONLY=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

case "${ARCH}" in
    x86_64|amd64)
        RPM_ARCH="x86_64"
        DEB_ARCH="amd64"
        ;;
    aarch64|arm64)
        RPM_ARCH="aarch64"
        DEB_ARCH="arm64"
        ;;
    *)
        echo "Unsupported architecture: ${ARCH} (expected x86_64 or aarch64)" >&2
        exit 1
        ;;
esac

require_cmd() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Missing required command: $1" >&2
        exit 1
    fi
}

require_cmd curl
require_cmd gpg
require_cmd python3
require_cmd sha256sum
if [[ "${CHECK_ONLY}" -eq 0 ]]; then
    require_cmd ar
    require_cmd tar
    require_cmd rpmbuild
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

GNUPGHOME="${WORK_DIR}/gnupg"
mkdir -p "${GNUPGHOME}"
chmod 700 "${GNUPGHOME}"
export GNUPGHOME

echo "==> Downloading and verifying Anthropic GPG key..." >&2
KEY_FILE="${WORK_DIR}/key.asc"
curl -fsSL "${KEY_URL}" -o "${KEY_FILE}"

ACTUAL_FPR="$(gpg --batch --with-colons --import-options show-only --import "${KEY_FILE}" 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')"
if [[ "${ACTUAL_FPR}" != "${EXPECTED_FPR}" ]]; then
    echo "GPG fingerprint mismatch!" >&2
    echo "  Expected: ${EXPECTED_FPR}" >&2
    echo "  Actual:   ${ACTUAL_FPR}" >&2
    exit 1
fi
gpg --batch --import "${KEY_FILE}" >/dev/null 2>&1

echo "==> Fetching and verifying APT release metadata..." >&2
INRELEASE_FILE=""
if curl -fsSL "${REPO_BASE}/dists/stable/Release" -o "${WORK_DIR}/Release"     && curl -fsSL "${REPO_BASE}/dists/stable/Release.gpg" -o "${WORK_DIR}/Release.gpg"; then
    echo "==> Verifying Release + Release.gpg..." >&2
    if gpg --batch --verify "${WORK_DIR}/Release.gpg" "${WORK_DIR}/Release" >&2; then
        INRELEASE_FILE="${WORK_DIR}/Release"
    else
        echo "==> Release.gpg verification failed, trying InRelease..." >&2
    fi
fi

if [[ -z "${INRELEASE_FILE}" ]]; then
    if curl -fsSL "${REPO_BASE}/dists/stable/InRelease" -o "${WORK_DIR}/InRelease"; then
        echo "==> Verifying InRelease..." >&2
        if command -v gpgv >/dev/null 2>&1; then
            gpg --batch --export "${EXPECTED_FPR}" > "${WORK_DIR}/trusted.gpg"
            if gpgv --keyring "${WORK_DIR}/trusted.gpg" "${WORK_DIR}/InRelease" >&2; then
                INRELEASE_FILE="${WORK_DIR}/InRelease"
            fi
        fi
        if [[ -z "${INRELEASE_FILE}" ]] && gpg --batch --verify "${WORK_DIR}/InRelease" >&2; then
            INRELEASE_FILE="${WORK_DIR}/InRelease"
        fi
    fi
fi

if [[ -z "${INRELEASE_FILE}" ]]; then
    echo "Failed to verify APT release metadata (Release+Release.gpg and InRelease)" >&2
    exit 1
fi

echo "==> Downloading Packages index for ${DEB_ARCH}..." >&2
PACKAGES_REL_GZ="main/binary-${DEB_ARCH}/Packages.gz"
PACKAGES_REL="main/binary-${DEB_ARCH}/Packages"
PACKAGES_FILE="${WORK_DIR}/Packages"

# Try Packages.gz first, fall back to uncompressed Packages
if curl -fsSL "${REPO_BASE}/dists/stable/${PACKAGES_REL_GZ}" -o "${WORK_DIR}/Packages.gz" 2>/dev/null; then
    SELECTED_REL="${PACKAGES_REL_GZ}"
    SELECTED_FILE="${WORK_DIR}/Packages.gz"
    gzip -dc "${WORK_DIR}/Packages.gz" > "${PACKAGES_FILE}"
else
    curl -fsSL "${REPO_BASE}/dists/stable/${PACKAGES_REL}" -o "${PACKAGES_FILE}"
    SELECTED_REL="${PACKAGES_REL}"
    SELECTED_FILE="${PACKAGES_FILE}"
fi

# Verify Packages file SHA-256 against InRelease
EXPECTED_PKG_SHA="$(python3 - "${INRELEASE_FILE}" "${SELECTED_REL}" <<'PY'
import sys

inrelease_path, target_rel = sys.argv[1], sys.argv[2]
in_sha256 = False
with open(inrelease_path, "r", encoding="utf-8", errors="replace") as f:
    for line in f:
        stripped = line.strip()
        if stripped == "SHA256:":
            in_sha256 = True
            continue
        if in_sha256:
            if not line.startswith(" ") and not line.startswith("\t"):
                break
            parts = stripped.split()
            if len(parts) == 3 and parts[2] == target_rel:
                print(parts[0])
                sys.exit(0)
sys.exit(1)
PY
)" || {
    echo "Could not find SHA256 for ${SELECTED_REL} in InRelease" >&2
    exit 1
}

ACTUAL_PKG_SHA="$(sha256sum "${SELECTED_FILE}" | awk '{print $1}')"
if [[ "${ACTUAL_PKG_SHA}" != "${EXPECTED_PKG_SHA}" ]]; then
    echo "Packages index SHA256 mismatch!" >&2
    echo "  Expected: ${EXPECTED_PKG_SHA}" >&2
    echo "  Actual:   ${ACTUAL_PKG_SHA}" >&2
    exit 1
fi

# Parse latest claude-desktop stanza from Packages
META="$(python3 - "${PACKAGES_FILE}" "${PKG_NAME}" <<'PY'
import sys

packages_path, pkg_name = sys.argv[1], sys.argv[2]
stanzas = []
current = {}
with open(packages_path, "r", encoding="utf-8", errors="replace") as f:
    for raw in f:
        line = raw.rstrip("\n")
        if not line:
            if current.get("Package") == pkg_name:
                stanzas.append(current)
            current = {}
            continue
        if ":" in line and not line[0].isspace():
            k, v = line.split(":", 1)
            current[k.strip()] = v.strip()
    if current.get("Package") == pkg_name:
        stanzas.append(current)

if not stanzas:
    print(f"Package {pkg_name} not found in Packages index", file=sys.stderr)
    sys.exit(1)

def ver_key(v: str):
    parts = []
    for chunk in v.replace("-", ".").replace("~", ".").split("."):
        parts.append((0, int(chunk)) if chunk.isdigit() else (1, chunk))
    return parts

latest = max(stanzas, key=lambda s: ver_key(s.get("Version", "0")))
print(latest["Version"])
print(latest["Filename"])
print(latest["SHA256"])
PY
)"

DEB_VERSION="$(echo "${META}" | sed -n '1p')"
DEB_FILENAME="$(echo "${META}" | sed -n '2p')"
DEB_SHA256="$(echo "${META}" | sed -n '3p')"

# RPM Version cannot contain '-' or ':'
RPM_VERSION="${DEB_VERSION//-/.}"
RPM_VERSION="${RPM_VERSION//:/_}"

if [[ "${CHECK_ONLY}" -eq 1 ]]; then
    echo "${RPM_VERSION}"
    exit 0
fi

echo "==> Latest ${PKG_NAME} (${DEB_ARCH}): ${DEB_VERSION} -> RPM version ${RPM_VERSION}" >&2

DEB_FILE="${WORK_DIR}/$(basename "${DEB_FILENAME}")"
echo "==> Downloading ${DEB_FILENAME}..." >&2
curl -fsSL "${REPO_BASE}/${DEB_FILENAME}" -o "${DEB_FILE}"

echo "==> Verifying .deb SHA-256..." >&2
ACTUAL_DEB_SHA="$(sha256sum "${DEB_FILE}" | awk '{print $1}')"
if [[ "${ACTUAL_DEB_SHA}" != "${DEB_SHA256}" ]]; then
    echo ".deb SHA256 mismatch!" >&2
    echo "  Expected: ${DEB_SHA256}" >&2
    echo "  Actual:   ${ACTUAL_DEB_SHA}" >&2
    exit 1
fi

RPM_TOPDIR="${WORK_DIR}/rpmbuild"
mkdir -p "${RPM_TOPDIR}"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
EXTRACTED_DIR="${RPM_TOPDIR}/SOURCES/extracted"
mkdir -p "${EXTRACTED_DIR}"

echo "==> Extracting .deb payload..." >&2
(
    cd "${WORK_DIR}"
    ar x "${DEB_FILE}"
    DATA_TAR="$(ls data.tar.* | head -n 1)"
    tar -xf "${DATA_TAR}" -C "${EXTRACTED_DIR}"
)

# Embed signed DNF repository config and public GPG key so 'dnf update' works automatically
if [[ -f "${REPO_ROOT}/gpg-key.asc" ]]; then
    mkdir -p "${EXTRACTED_DIR}/etc/pki/rpm-gpg" "${EXTRACTED_DIR}/etc/yum.repos.d"
    cp -f "${REPO_ROOT}/gpg-key.asc" "${EXTRACTED_DIR}/etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm"
    chmod 644 "${EXTRACTED_DIR}/etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm"
    cat > "${EXTRACTED_DIR}/etc/yum.repos.d/claude-desktop-rpm.repo" <<'REPOEOF'
[claude-desktop-rpm]
name=Claude Desktop RPM (unofficial, cpm2608)
baseurl=https://cpm2608.github.io/claude-desktop-rpm/rpm/$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm
REPOEOF
    chmod 644 "${EXTRACTED_DIR}/etc/yum.repos.d/claude-desktop-rpm.repo"
fi

echo "==> Building RPM for ${RPM_ARCH}..." >&2
rpmbuild -bb "${SPEC_FILE}" \
    --target "${RPM_ARCH}" \
    --define "_topdir ${RPM_TOPDIR}" \
    --define "pkg_version ${RPM_VERSION}" \
    --define "pkg_release ${RELEASE}" \
    --define "source_dir ${EXTRACTED_DIR}"

mkdir -p "${OUT_DIR}"
find "${RPM_TOPDIR}/RPMS" -name '*.rpm' -exec cp -f {} "${OUT_DIR}/" \;

echo "==> Built RPM(s) in ${OUT_DIR}:" >&2
ls -lh "${OUT_DIR}"/*.rpm >&2
