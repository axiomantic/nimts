import? 'justfile.local'

default:
    @just --list

# 1. Dependency Setup
setup:
    npm install
    nimble install --depsOnly -y

# 2. Test Suite Execution
test:
    @just test-nim
    @just test-ts
    @just test-py

test-nim:
    nimble test
    @find tests -maxdepth 1 -type f -perm -u+x ! -name "*.*" -delete 2>/dev/null || true

test-fast:
    nimble testFast
    @find tests -maxdepth 1 -type f -perm -u+x ! -name "*.*" -delete 2>/dev/null || true

test-ts:
    @just compile-wasm
    npx vitest run

test-py:
    @if [ -n "${VIRTUAL_ENV:-}" ] && [ -x "${VIRTUAL_ENV}/bin/pytest" ]; then \
        "${VIRTUAL_ENV}/bin/pytest" -q tests/test_headerkit_ts_wasm.py; \
    elif [ -x .venv/bin/pytest ]; then \
        .venv/bin/pytest -q tests/test_headerkit_ts_wasm.py; \
    else \
        pytest -q tests/test_headerkit_ts_wasm.py; \
    fi

# Generate C-ABI WebAssembly .d.ts declarations via HeaderKit
gen-cabi-dts:
    @if [ -n "${VIRTUAL_ENV:-}" ] && [ -x "${VIRTUAL_ENV}/bin/python3" ]; then \
        "${VIRTUAL_ENV}/bin/python3" scripts/gen_cabi_dts.py --default-targets; \
    elif [ -x .venv/bin/python3 ]; then \
        .venv/bin/python3 scripts/gen_cabi_dts.py --default-targets; \
    else \
        python3 scripts/gen_cabi_dts.py --default-targets; \
    fi

# 3. Linter Execution
lint:
    @just lint-nim
    @just lint-ts

lint-nim:
    nph --check .
    nimble check

# Nimony (Nim 3.0 preview) strict compatibility check
check-nimony:
    @if command -v nimony >/dev/null 2>&1; then \
        nimony check src/nimts.nim; \
    else \
        nim check --experimental:strictFuncs --experimental:strictDefs src/nimts.nim; \
    fi

lint-ts:
    npm run lint

# 4. Formatter Execution
fmt:
    nph .
    npm run fmt

# 5. Build Artifacts
build:
    @just compile-wasm
    npm run build

# Compile Nim to WebAssembly
compile-wasm:
    bash scripts/compile_wasm.sh

# 8. Clean Build Artifacts
clean:
    rm -rf nimcache htmldocs site docs/dist docs/.astro tools/docgen dist .venv
    find . -name '*.exe' -delete
    find tests -maxdepth 1 -type f -perm -u+x ! -name "*.*" -delete 2>/dev/null || true

# Clean local build and test nimcaches
clean-cache:
    rm -rf nimcache

# 9. Secret Scanning
check-secrets:
    @if command -v gitleaks >/dev/null 2>&1; then \
        gitleaks detect -v; \
    elif command -v pre-commit >/dev/null 2>&1; then \
        pre-commit run gitleaks --all-files; \
    else \
        echo "Error: neither gitleaks nor pre-commit found. Install gitleaks or pre-commit." >&2; exit 1; \
    fi

# 10. Repository Security & Branch Protection
protect-repo:
    python3 scripts/protect_repo.py

check-protection:
    python3 scripts/protect_repo.py --check

# 11. Upstream Template Synchronization & Onboarding
finish-onboarding *FLAGS:
    python3 scripts/onboard.py finish {{ FLAGS }}

update-template:
    #!/usr/bin/env bash
    set -euo pipefail
    PREV_REF=$(git log -1 --grep="Polyform-Template-Ref:" --format="%(trailers:key=Polyform-Template-Ref,valueonly)" 2>/dev/null || true)
    if [ -z "$PREV_REF" ]; then
        PREV_REF=$(grep '^_commit:' .copier-answers.yml 2>/dev/null | cut -d' ' -f2 || echo "unknown")
    fi
    uvx copier update --trust
    NEW_REF=$(grep '^_commit:' .copier-answers.yml 2>/dev/null | cut -d' ' -f2 || echo "HEAD")
    python3 scripts/onboard.py rearm --from "$PREV_REF" --to "$NEW_REF"
