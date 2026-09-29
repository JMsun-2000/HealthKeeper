"""Create .venv and install Training/requirements.txt (no shell scripts)."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

TRAINING_ROOT = Path(__file__).resolve().parents[1]
REQUIREMENTS_TRAIN = TRAINING_ROOT / "requirements-train.txt"
REQUIREMENTS_EXPORT = TRAINING_ROOT / "requirements-export.txt"
REQUIREMENTS_FULL = TRAINING_ROOT / "requirements.txt"
VENV_DIR = TRAINING_ROOT / ".venv"

TRUSTED_HOSTS = ("pypi.org", "files.pythonhosted.org", "pypi.python.org")
CA_BUNDLE = VENV_DIR / "pip-ca-bundle.pem"
# Intermediate CAs for Autodesk SSL inspection (root is often trust-only, not exported).
CORP_CA_LABELS = (
    "AutoDesk WW HQ Forward Trust CA",
    "AutoDesk WW HQ-47356Forward Trust CA",
)


def pick_python(explicit: str | None) -> str:
    if explicit:
        if shutil.which(explicit) is None:
            raise SystemExit(f"Python not found: {explicit}")
        return explicit
    for candidate in ("python3.13", "python3.12", "python3.11", "python3.10", "python3"):
        if shutil.which(candidate):
            return candidate
    raise SystemExit("No python3 found. Install Python 3.11+ (Homebrew or python.org).")


def venv_python() -> Path:
    return VENV_DIR / "bin" / "python"


def trusted_host_flags() -> list[str]:
    flags: list[str] = []
    for host in TRUSTED_HOSTS:
        flags.extend(["--trusted-host", host])
    return flags


def build_ca_bundle(python: Path) -> Path | None:
    """certifi + macOS keychains + Autodesk forward-trust CAs (fixes corp SSL verify)."""
    try:
        certifi_path = subprocess.check_output(
            [str(python), "-c", "import certifi; print(certifi.where())"],
            text=True,
        ).strip()
    except subprocess.CalledProcessError:
        return None

    parts: list[bytes] = [Path(certifi_path).read_bytes()]
    for keychain in (
        "/Library/Keychains/System.keychain",
        "/System/Library/Keychains/SystemRootCertificates.keychain",
        Path.home() / "Library/Keychains/login.keychain-db",
    ):
        try:
            parts.append(
                subprocess.check_output(
                    ["security", "find-certificate", "-a", "-p", str(keychain)],
                    stderr=subprocess.DEVNULL,
                )
            )
        except (subprocess.CalledProcessError, FileNotFoundError):
            continue
    for label in CORP_CA_LABELS:
        try:
            parts.append(
                subprocess.check_output(
                    ["security", "find-certificate", "-c", label, "-p"],
                    stderr=subprocess.DEVNULL,
                )
            )
        except (subprocess.CalledProcessError, FileNotFoundError):
            continue

    CA_BUNDLE.parent.mkdir(parents=True, exist_ok=True)
    CA_BUNDLE.write_bytes(b"".join(parts))
    return CA_BUNDLE


def pip_env(python: Path) -> dict[str, str]:
    env = os.environ.copy()
    bundle = build_ca_bundle(python)
    if bundle is not None:
        env["SSL_CERT_FILE"] = str(bundle)
        env["REQUESTS_CA_BUNDLE"] = str(bundle)
        env["PIP_CERT"] = str(bundle)
    return env


def run_pip(python: Path, *pip_args: str) -> None:
    cmd = [str(python), "-m", "pip", *pip_args]
    print("+", " ".join(cmd))
    subprocess.run(cmd, check=True, cwd=TRAINING_ROOT, env=pip_env(python))


def pip_install_requirements(
    python: Path, requirements: Path, *, trusted_host: bool
) -> None:
    extra = trusted_host_flags() if trusted_host else []
    run_pip(python, "install", *extra, "-r", str(requirements))


def ensure_venv(
    *,
    python: str | None = None,
    recreate: bool = False,
    trusted_host: bool = False,
    upgrade_pip: bool = True,
    train_only: bool = True,
) -> int:
    if recreate and VENV_DIR.exists():
        print(f"Removing {VENV_DIR}")
        shutil.rmtree(VENV_DIR)

    base = pick_python(python)
    print(f"Using: {subprocess.check_output([base, '--version'], text=True).strip()} ({shutil.which(base)})")

    if not VENV_DIR.is_dir():
        print(f"Creating {VENV_DIR}")
        subprocess.run([base, "-m", "venv", str(VENV_DIR)], check=True, cwd=TRAINING_ROOT)
    else:
        print(f"Reusing existing {VENV_DIR} (pass --recreate to start fresh)")

    py = venv_python()
    if not py.is_file():
        raise SystemExit(f"Broken venv: missing {py}")

    pip_extra = trusted_host_flags() if trusted_host else []

    if upgrade_pip:
        try:
            run_pip(py, "install", *pip_extra, "--upgrade", "pip")
        except subprocess.CalledProcessError:
            print("pip upgrade skipped (often SSL on corporate networks; continuing).")

    requirements = REQUIREMENTS_TRAIN if train_only else REQUIREMENTS_FULL
    if not requirements.is_file():
        raise SystemExit(f"Missing {requirements}")
    print(f"Installing from {requirements.name}" + (" (train only)" if train_only else " (train + export)"))

    def install_reqs(trusted: bool) -> None:
        pip_install_requirements(py, requirements, trusted_host=trusted)

    try:
        install_reqs(trusted_host)
    except subprocess.CalledProcessError:
        if trusted_host:
            print(
                "\npip install failed even with --trusted-host.\n"
                "Try another network, or set SSL_CERT_FILE to your company root CA.\n",
                file=sys.stderr,
            )
            return 1
        print(
            "\nStandard pip verify failed (common on corporate SSL inspection). "
            "Retrying with --trusted-host …"
        )
        try:
            install_reqs(True)
        except subprocess.CalledProcessError:
            print(
                "\npip install still failed.\n"
                "If you see SSL errors: python main.py setup (uses a macOS CA bundle automatically).\n"
                "If you see 503 on files.pythonhosted.org: your corporate proxy blocks PyPI wheels.\n"
                "  → Use phone hotspot / home Wi‑Fi once, run: python main.py setup --no-upgrade-pip\n"
                "  → Or ask IT to allow https://files.pythonhosted.org\n"
                "Manual CA file:\n"
                "  export SSL_CERT_FILE=/path/to/company-root-ca.pem\n"
                "  export REQUESTS_CA_BUNDLE=\"$SSL_CERT_FILE\"\n"
                "  python main.py setup --trusted-host --no-upgrade-pip\n",
                file=sys.stderr,
            )
            return 1

    print("\nEnvironment ready.")
    print(f"  Interpreter: {py}")
    print("  Cursor: Python: Select Interpreter → Training/.venv/bin/python")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Create .venv and install dependencies")
    parser.add_argument("--python", default=None, help="e.g. python3.12")
    parser.add_argument("--recreate", action="store_true", help="Delete .venv and recreate")
    parser.add_argument(
        "--trusted-host",
        action="store_true",
        help="Use pip --trusted-host for PyPI (prototype / corp SSL workaround)",
    )
    parser.add_argument("--no-upgrade-pip", action="store_true")
    parser.add_argument(
        "--with-export",
        action="store_true",
        help="Also install coremltools (only needed for python main.py export)",
    )
    args = parser.parse_args()
    return ensure_venv(
        python=args.python,
        recreate=args.recreate,
        trusted_host=args.trusted_host,
        upgrade_pip=not args.no_upgrade_pip,
        train_only=not args.with_export,
    )


if __name__ == "__main__":
    sys.exit(main())
