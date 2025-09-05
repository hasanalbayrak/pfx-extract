# pfx-extract

A simple, cross-platform Bash script to extract **certificate** and **private keys** from a `.pfx` / `.p12` bundle using OpenSSL.  
Works on **macOS** and **Linux**.

---

## Features
- Extracts:
  - `<basename>.crt` — Certificate
  - `<basename>.key` — Encrypted private key
  - `<basename>.key.decrypted` — Decrypted private key (no passphrase)
  - `<basename>.ca-bundle.crt` — (Optional) CA chain if present
- Standardized English CLI help and logging
- Safe overwrite prompts (or force with `-y`)
- Supports environment variables for CI/CD
- Compatible with OpenSSL 3 (via Homebrew on macOS)

---

## Installation

### macOS (Apple Silicon)
```bash
brew install openssl@3

# Clone repo
git clone https://github.com/hasanalbayrak/pfx-extract.git
cd pfx-extract

# Make it globally available
chmod +x pfx-extract
sudo mv pfx-extract /opt/homebrew/bin/pfx-extract
```

### macOS (Intel x86)
```bash
brew install openssl@3

# Clone repo
git clone https://github.com/hasanalbayrak/pfx-extract.git
cd pfx-extract

# Make it globally available
chmod +x pfx-extract
sudo mv pfx-extract /usr/local/bin/pfx-extract
```

### Linux
```
git clone https://github.com/hasanalbayrak/pfx-extract.git
cd pfx-extract

chmod +x pfx-extract
sudo mv pfx-extract /usr/local/bin/pfx-extract
```

### Check
```
pfx-extract --version
```

---

## Usage

```bash
pfx-extract [options] <pfx-file> [basename]
```

- `<pfx-file>`: Path to the input `.pfx` or `.p12` file.
- `[basename]`: Optional base name for output files (default: input filename without extension).

---

## Options

```
  -h, --help          Show this help message and exit
  -y, --yes           Overwrite existing files without prompting
  -p, --password      Password for the PFX file (if not provided, prompts securely)
  --version           Show version information and exit
```

---

## Environment Variables

- `PFX_PASSWORD`: Alternative to `--password` option; use to provide the PFX password in CI/CD environments securely.
- `OPENSSL_BIN`: Specify a custom path to the `openssl` binary if not in the system PATH.

---

## Examples

Extract from `mycert.pfx` with default basename:

```bash
pfx-extract mycert.pfx
```

Extract with specified basename and no prompts (overwrite):

```bash
pfx-extract -y mycert.pfx myoutput
```

Provide password via environment variable (useful in CI):

```bash
export PFX_PASSWORD="secret"
pfx-extract mycert.pfx
```