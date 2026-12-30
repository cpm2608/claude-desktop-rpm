# claude-desktop-rpm

Reempaquetado **no oficial** de [Claude Desktop para Linux](https://code.claude.com/docs/es/desktop-linux) en formato `.rpm` para **Fedora** (`x86_64` y `aarch64`).

El script descarga los binarios directamente desde el repositorio APT oficial de Anthropic (`https://downloads.claude.ai/claude-desktop/apt/stable`), verifica la firma **GPG** (`31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE`) y los checksums **SHA-256** antes de extraer el `.deb` sin modificarlo y construir el paquete `.rpm`.

> **Aviso:** Este proyecto no está afiliado ni respaldado por Anthropic. Claude Desktop es software propietario sujeto a los términos de servicio de Anthropic.

## Instalación en Fedora (desde GitHub Releases)

1. Descarga el `.rpm` correspondiente a tu arquitectura (`x86_64` o `aarch64`) y `SHA256SUMS.txt` desde la pestaña **Releases**.
2. (Opcional) Verifica la integridad:
   ```bash
   sha256sum -c --ignore-missing SHA256SUMS.txt
   ```
3. Instala con `dnf`:
   ```bash
   sudo dnf install ./claude-desktop-*.rpm
   ```

## Compilar el `.rpm` localmente

Instala las dependencias de empaquetado en Fedora:

```bash
sudo dnf install rpm-build binutils tar gzip gnupg2 curl python3
```

Ejecuta el script de compilación:

```bash
chmod +x scripts/build-rpm.sh
./scripts/build-rpm.sh --arch x86_64 --out-dir dist
```

El `.rpm` generado quedará en `dist/`.

Para comprobar únicamente la última versión publicada por Anthropic:

```bash
./scripts/build-rpm.sh --check-only
```

## Actualización automática con GitHub Actions

El workflow [`.github/workflows/build-rpm.yml`](.github/workflows/build-rpm.yml):

- Revisa diariamente (`08:00 UTC`) la última versión en el repositorio APT de Anthropic.
- Si existe una versión nueva sin Release asociado, compila los paquetes `.rpm` para `x86_64` y `aarch64` dentro de un contenedor `fedora:latest`.
- Publica automáticamente un GitHub Release (`v<versión>`) con los archivos `.rpm` y `SHA256SUMS.txt`.

## Estructura del proyecto

- [`claude-desktop.spec`](claude-desktop.spec): Especificación RPM (dependencias Fedora, permisos de `chrome-sandbox`, actualización de iconos/desktop database).
- [`scripts/build-rpm.sh`](scripts/build-rpm.sh): Descarga verificada (GPG + SHA-256), extracción del `.deb` y ejecución de `rpmbuild`.
- [`.github/workflows/build-rpm.yml`](.github/workflows/build-rpm.yml): CI/CD para compilación y publicación automática de Releases.

## Licencia

Los scripts y archivos de empaquetado de este repositorio están bajo licencia [MIT](LICENSE).
