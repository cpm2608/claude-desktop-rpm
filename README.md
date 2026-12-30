# claude-desktop-rpm

Reempaquetado **no oficial** de [Claude Desktop para Linux](https://code.claude.com/docs/es/desktop-linux) en formato `.rpm` firmado con GPG para **Fedora** (`x86_64`), con repositorio **DNF** alojado en GitHub Pages para recibir actualizaciones con `sudo dnf update`.

> **Aviso:** Este proyecto no está afiliado ni respaldado por Anthropic. Claude Desktop es software propietario sujeto a los términos de servicio de Anthropic.

## Instalación en Fedora (con actualizaciones por `dnf update`)

```bash
sudo curl -fsSLo /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm https://cpm2608.github.io/claude-desktop-rpm/gpg-key.asc
sudo rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm
sudo tee /etc/yum.repos.d/claude-desktop-rpm.repo <<'EOF'
[claude-desktop-rpm]
name=Claude Desktop RPM (unofficial, cpm2608)
baseurl=https://cpm2608.github.io/claude-desktop-rpm/rpm/$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm
EOF
sudo dnf install --refresh claude-desktop
```

Una vez instalado, `sudo dnf update` detectará e instalará las nuevas versiones automáticamente.

## Instalación directa desde Releases

Si descargas el `.rpm` desde la pestaña **Releases**:

```bash
sudo curl -fsSLo /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm https://cpm2608.github.io/claude-desktop-rpm/gpg-key.asc
sudo rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm
sudo dnf install ./claude-desktop-*.rpm
```

El propio paquete incluye el archivo `/etc/yum.repos.d/claude-desktop-rpm.repo` y la clave pública `/etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-rpm`.

## Verificación de firmas

- **Upstream (Anthropic APT):** clave GPG `31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE` y verificación SHA-256 antes de empaquetar.
- **Repositorio RPM (`cpm2608`):** clave GPG `12C3E44C41013CA20DB4CF861C45BC5EBD5C57A8` (`gpgcheck=1` y `repo_gpgcheck=1`).

## Actualización automática

El workflow [`.github/workflows/build-rpm.yml`](.github/workflows/build-rpm.yml):

1. Revisa diariamente (`08:00 UTC`) la última versión en el repo APT de Anthropic.
2. Si hay una versión nueva, compila el `.rpm` para `x86_64` en un contenedor `fedora:latest`.
3. Firma el `.rpm` y genera la metadata `repodata/` firmada con `createrepo_c`.
4. Publica el **GitHub Release** y despliega el repositorio DNF en **GitHub Pages**.

## Licencia

Los scripts y archivos de empaquetado están bajo licencia [MIT](LICENSE).
