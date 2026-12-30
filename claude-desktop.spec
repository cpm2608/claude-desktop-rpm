%define debug_package %{nil}
%define __os_install_post %{nil}
%define __brp_check_rpaths %{nil}

# Supplied by scripts/build-rpm.sh via --define
%{!?pkg_version: %define pkg_version 0.0.0}
%{!?pkg_release: %define pkg_release 1}
%{!?source_dir:  %define source_dir %{_sourcedir}/extracted}

Name:           claude-desktop
Version:        %{pkg_version}
Release:        %{pkg_release}%{?dist}
Summary:        Claude Desktop for Linux (repackaged from Anthropic's official .deb)
License:        Proprietary
URL:            https://claude.ai/download

AutoReqProv:    no

# Core Electron / desktop runtime dependencies on Fedora
Requires:       alsa-lib
Requires:       at-spi2-atk
Requires:       at-spi2-core
Requires:       atk
Requires:       cairo
Requires:       cups-libs
Requires:       dbus-libs
Requires:       expat
Requires:       glib2
Requires:       glibc
Requires:       gtk3
Requires:       libX11
Requires:       libXcomposite
Requires:       libXdamage
Requires:       libXext
Requires:       libXfixes
Requires:       libXrandr
Requires:       libdrm
Requires:       libgcc
Requires:       libstdc++
Requires:       libxcb
Requires:       libxkbcommon
Requires:       libxshmfence
Requires:       mesa-libgbm
Requires:       nspr
Requires:       nss
Requires:       pango
Requires:       xdg-utils

# Helpful optional integrations
Recommends:     libappindicator-gtk3
Recommends:     libnotify
Recommends:     libsecret
# Do not recommend gnome-keyring: on KDE Plasma it hijacks org.freedesktop.secrets
# from ksecretd/KWallet and breaks access to existing wallet keys.

%description
Unofficial RPM repackaging of Anthropic's official Claude Desktop .deb release
for Fedora and RPM-based Linux distributions.

The upstream binary is extracted unmodified from Anthropic's signed APT
repository (https://downloads.claude.ai/claude-desktop/apt/stable) after GPG
and SHA-256 verification.

Also configures the signed GitHub Pages DNF repository so future updates are
delivered automatically via 'sudo dnf update'.

%prep
# Nothing to unpack; source_dir is pre-extracted by scripts/build-rpm.sh

%build
# Prebuilt binary package; nothing to compile

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}
cp -a %{source_dir}/* %{buildroot}/

# Ensure chrome-sandbox has the SUID bit if present (required by Electron sandbox)
find %{buildroot} -type f -name "chrome-sandbox" -exec chmod 4755 {} +

# Build %files list without claiming ownership of Fedora system directories
# (prevents conflicts with the 'filesystem' package on /usr/bin, /usr/lib, etc.)
python3 - <<'GENFILES'
import os

buildroot = os.path.abspath("%{buildroot}")
out_path = os.path.abspath("%{_builddir}/files.list")

skip_dirs = {
    "/", "/etc", "/etc/pki", "/etc/pki/rpm-gpg", "/etc/yum.repos.d",
    "/opt", "/usr", "/usr/bin", "/usr/lib", "/usr/lib64",
    "/usr/share", "/usr/share/applications", "/usr/share/doc",
    "/usr/share/icons", "/usr/share/icons/hicolor", "/usr/share/licenses",
    "/usr/share/lintian", "/usr/share/lintian/overrides",
    "/usr/share/man", "/usr/share/metainfo", "/usr/share/pixmaps",
}

def quote_rpm(path: str) -> str:
    return '"' + path.replace('\\', '\\\\').replace('"', '\\"').replace('%', '%%') + '"'

lines = []
for root, dirs, files in os.walk(buildroot, topdown=True):
    rel_root = "/" + os.path.relpath(root, buildroot).lstrip(".")
    rel_root = rel_root.rstrip("/") or "/"
    for d in sorted(dirs):
        full = os.path.join(root, d)
        rel = os.path.join(rel_root, d)
        if os.path.islink(full):
            lines.append(quote_rpm(rel))
        elif rel not in skip_dirs and (rel.startswith("/usr/lib/") or rel.startswith("/opt/")):
            lines.append("%dir " + quote_rpm(rel))
    for f in sorted(files):
        rel = os.path.join(rel_root, f)
        lines.append(quote_rpm(rel))

with open(out_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(lines) + "\n")
GENFILES

%files -f %{_builddir}/files.list

%post
if [ -f /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm ] && [ -x /usr/bin/rpm ]; then
    /usr/bin/rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm >/dev/null 2>&1 || true
fi
if [ -x /usr/bin/update-desktop-database ]; then
    /usr/bin/update-desktop-database -q /usr/share/applications || true
fi
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    /usr/bin/gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi

%postun
if [ $1 -eq 0 ]; then
    if [ -x /usr/bin/update-desktop-database ]; then
        /usr/bin/update-desktop-database -q /usr/share/applications || true
    fi
    if [ -x /usr/bin/gtk-update-icon-cache ]; then
        /usr/bin/gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
    fi
fi

%changelog
* Wed Dec 30 2026 Packager <179247908+cpm2608@users.noreply.github.com> - %{pkg_version}-%{pkg_release}
- Remove Recommends: gnome-keyring so Fedora KDE keeps using ksecretd/KWallet for org.freedesktop.secrets.
- Avoid claiming ownership of system directories (/usr/bin, /usr/lib, etc.) to fix filesystem package conflicts on Fedora.
- Automated repackage from Anthropic's official Debian repository with signed DNF repo integration.
