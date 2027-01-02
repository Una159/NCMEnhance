#!/bin/bash
set -euo pipefail
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_UPGRADE=1
export HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ANALYTICS=1
# Avoid replacing working preinstalled dependency kegs merely because formula metadata differs.
export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
echo "Runner: $RUNNER_ARCH"
brew --version
# Intel image can have OpenSSL 1.1 linked in /usr/local/bin.
# ldid requires OpenSSL 3; remove the conflicting links only,
# leaving both formulae installed on this disposable runner.
if [ "$RUNNER_ARCH" = "X64" ]; then
  if brew list --versions openssl@1.1 >/dev/null 2>&1; then
    brew unlink openssl@1.1
  fi
  stale="$(brew --prefix)/bin/openssl"
  if [ -L "$stale" ]; then
    case "$(readlink "$stale")" in
      */openssl@1.1/*) rm "$stale" ;;
    esac
  fi
fi
# Do not reinstall existing formulae; Homebrew can return 1
# for an already installed package with upgrades disabled.
for formula in xz make ldid; do
  echo "Checking $formula"
  if brew list --versions "$formula"; then
    continue
  fi
  limit=180
  if [ "$formula" = ldid ]; then
    # Install missing direct dependencies separately; reuse existing OpenSSL 3.
    for dep in openssl@3 libplist; do
      if ! brew list --versions "$dep"; then
        if [ "$RUNNER_ARCH" = "X64" ]; then
          python3 Scripts/retry-command.py 480 1 brew install "$dep"
        else
          python3 Scripts/retry-command.py 240 2 brew install "$dep"
        fi
      fi
    done
    if [ "$RUNNER_ARCH" = "X64" ]; then
      # No Intel bottle in current formula. Build only ldid against existing kegs.
      python3 Scripts/retry-command.py 480 1 brew install --ignore-dependencies --build-from-source ldid
    else
      python3 Scripts/retry-command.py 240 2 brew install --ignore-dependencies --force-bottle ldid
    fi
  else
    python3 Scripts/retry-command.py "$limit" 2 brew install "$formula"
  fi
done
GNU_MAKE="$(brew --prefix make)/libexec/gnubin"
LDID_BIN="$(brew --prefix ldid)/bin"
XZ_BIN="$(brew --prefix xz)/bin"
# Validate the actual binaries and use keg paths, not ambiguous
# global brew symlinks or the system's older GNU Make.
test -x "$GNU_MAKE/make"
test -x "$LDID_BIN/ldid"
test -x "$XZ_BIN/xz"
"$GNU_MAKE/make" --version
"$XZ_BIN/xz" --version
otool -L "$LDID_BIN/ldid"
# Exercise the signer on a disposable Mach-O before packaging.
printf 'int main(void) { return 0; }\n' > "$RUNNER_TEMP/ldid-smoke.c"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=15.0 \
  "$RUNNER_TEMP/ldid-smoke.c" -o "$RUNNER_TEMP/ldid-smoke"
"$LDID_BIN/ldid" -S "$RUNNER_TEMP/ldid-smoke"
"$LDID_BIN/ldid" -e "$RUNNER_TEMP/ldid-smoke" >/dev/null
printf '%s\n' "$GNU_MAKE" "$LDID_BIN" "$XZ_BIN" >> "$GITHUB_PATH"
