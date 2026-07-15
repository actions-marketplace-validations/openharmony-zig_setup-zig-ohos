#!/usr/bin/env bash

set -euo pipefail
export LC_ALL=C

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
MOCK_BIN="${ROOT_DIR}/tests/mocks"
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/setup-zig-ohos-tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT

mkdir -p "$TEST_DIR/fixtures/zig-fixture"
printf '#!/usr/bin/env bash\necho 0.16.0-test\n' > "$TEST_DIR/fixtures/zig-fixture/zig"
chmod +x "$TEST_DIR/fixtures/zig-fixture/zig"
tar -C "$TEST_DIR/fixtures" -cJf "$TEST_DIR/fixtures/zig.tar.xz" zig-fixture
tar -C "$TEST_DIR/fixtures" -czf "$TEST_DIR/fixtures/zig.tar.gz" zig-fixture

assert_contains() {
    local file="$1"
    local expected="$2"

    if ! grep -Fq "$expected" "$file"; then
        echo "Expected to find '$expected' in $file" >&2
        sed -n '1,200p' "$file" >&2
        exit 1
    fi
}

run_success_case() {
    local name="$1"
    local architecture="$2"
    local available="$3"
    local expected_archive="$4"
    local expected_platform="$5"
    local case_dir="$TEST_DIR/$name"

    mkdir -p "$case_dir/home"
    : > "$case_dir/github-path"
    : > "$case_dir/github-output"
    : > "$case_dir/curl.log"

    env \
        PATH="$MOCK_BIN:$PATH" \
        HOME="$case_dir/home" \
        OSTYPE="linux-ohos" \
        INPUT_TAG="test+tag" \
        INPUT_CACHE="false" \
        INPUT_WAS_CACHED="false" \
        GITHUB_PATH="$case_dir/github-path" \
        GITHUB_OUTPUT="$case_dir/github-output" \
        MOCK_UNAME_M="$architecture" \
        MOCK_AVAILABLE="$available" \
        MOCK_FIXTURES="$TEST_DIR/fixtures" \
        MOCK_CURL_LOG="$case_dir/curl.log" \
        bash "$ROOT_DIR/install.sh" > "$case_dir/install.log" 2>&1

    assert_contains "$case_dir/curl.log" "head https://github.com/openharmony-zig/zig-patch/releases/download/test%2Btag/${expected_archive}.tar.xz"
    assert_contains "$case_dir/curl.log" "download https://github.com/openharmony-zig/zig-patch/releases/download/test%2Btag/${expected_archive}.tar.${available}"
    assert_contains "$case_dir/github-output" "zig-version=0.16.0-test"
    assert_contains "$case_dir/github-output" "platform=${expected_platform}"
}

run_success_case \
    ohos-aarch64 aarch64 xz \
    zig-aarch64-linux-ohos-baseline ohos-arm64
run_success_case \
    ohos-armv7 armv7l xz \
    'zig-arm-linux-ohoseabi-generic+v7a' ohos-arm
run_success_case \
    ohos-x86_64 x86_64 xz \
    zig-x86_64-linux-ohos-baseline ohos-x86_64
run_success_case \
    gz-fallback aarch64 gz \
    zig-aarch64-linux-ohos-baseline ohos-arm64

missing_dir="$TEST_DIR/missing"
mkdir -p "$missing_dir/home"
: > "$missing_dir/github-path"
: > "$missing_dir/github-output"
: > "$missing_dir/curl.log"

if env \
    PATH="$MOCK_BIN:$PATH" \
    HOME="$missing_dir/home" \
    OSTYPE="linux-ohos" \
    INPUT_TAG="missing" \
    INPUT_CACHE="false" \
    INPUT_WAS_CACHED="false" \
    GITHUB_PATH="$missing_dir/github-path" \
    GITHUB_OUTPUT="$missing_dir/github-output" \
    MOCK_UNAME_M="aarch64" \
    MOCK_AVAILABLE="none" \
    MOCK_FIXTURES="$TEST_DIR/fixtures" \
    MOCK_CURL_LOG="$missing_dir/curl.log" \
    bash "$ROOT_DIR/install.sh" > "$missing_dir/install.log" 2>&1; then
    echo "Expected the missing archive case to fail" >&2
    exit 1
fi

assert_contains "$missing_dir/curl.log" ".tar.xz"
assert_contains "$missing_dir/curl.log" ".tar.gz"
assert_contains "$missing_dir/install.log" "Error: No Zig OHOS archive found"

echo "All install tests passed"
