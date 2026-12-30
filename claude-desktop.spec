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
Recommends:     gnome-keyring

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

%files
/*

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
- Automated repackage from Anthropic's official Debian repository with signed DNF repo integration.
