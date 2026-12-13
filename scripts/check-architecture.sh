#!/usr/bin/env bash
set -u

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
package_root="$root/Packages/HouseKit"
sources_root="$package_root/Sources"
status=0
reported=""

report() {
  local key="$1:$2"
  case "$reported" in
  *"|$key|"*) return 0 ;;
  esac
  reported="$reported|$key|"
  printf '%s:%s: %s\n' "$1" "$2" "$3"
  status=1
}

swift_files() {
  find "$1" \( -name .build -o -name .swiftpm \) -prune -o -type f -name '*.swift' -print | sort
}

import_lines() {
  grep -nE '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]' "$1" || true
}

module_name() {
  sed -E 's/^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]+(typealias[[:space:]]+|struct[[:space:]]+|class[[:space:]]+|enum[[:space:]]+|func[[:space:]]+|let[[:space:]]+|var[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*).*/\3/' <<<"$1"
}

check_allowed_imports() {
  local dir="$1"
  shift
  local allowed=" $* "
  local file entry line code module layer

  [[ -d "$dir" ]] || return 0
  layer="${dir#"$sources_root"/}"

  while IFS= read -r file; do
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      line="${entry%%:*}"
      code="${entry#*:}"
      module="$(module_name "$code")"
      [[ "$allowed" == *" $module "* ]] && continue
      report "$file" "$line" "import $module is not allowed in $layer"
    done < <(import_lines "$file")
  done < <(swift_files "$dir")
}

check_forbidden_imports() {
  local excluded_prefix="$1"
  local allowed_note="$2"
  shift 2
  local forbidden=" $* "
  local file entry line code module

  while IFS= read -r file; do
    if [[ -n "$excluded_prefix" && "$file" == "$excluded_prefix"/* ]]; then
      continue
    fi
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      line="${entry%%:*}"
      code="${entry#*:}"
      module="$(module_name "$code")"
      [[ "$forbidden" == *" $module "* ]] || continue
      report "$file" "$line" "import $module is allowed only in $allowed_note"
    done < <(import_lines "$file")
  done < <(swift_files "$package_root")
}

check_allowed_imports "$sources_root/HouseDomain" Foundation simd
check_allowed_imports "$sources_root/HouseApplication" Foundation simd HouseDomain
check_allowed_imports "$sources_root/HouseExportFormats" Foundation simd HouseDomain
check_forbidden_imports "$sources_root/HouseInfrastructure" Sources/HouseInfrastructure RoomPlan ARKit ModelIO
check_forbidden_imports "" "the HouseScan app target" SwiftUI

app_root="$root/HouseScan"

all_swift_files() {
  find "$root" \
    \( -name .build -o -name .swiftpm -o -name .git -o -name DerivedData -o -name '*.xcodeproj' \) -prune \
    -o -type f -name '*.swift' -print | sort
}

check_imports_outside_app() {
  local module="$1"
  local file entry line code name

  while IFS= read -r file; do
    [[ "$file" == "$app_root"/* ]] && continue
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      line="${entry%%:*}"
      code="${entry#*:}"
      name="$(module_name "$code")"
      [[ "$name" == "$module" ]] || continue
      report "$file" "$line" "import $module is allowed only under HouseScan/"
    done < <(import_lines "$file")
  done < <(all_swift_files)
}

check_app_imports() {
  local file entry line code name

  [[ -d "$app_root" ]] || return 0

  while IFS= read -r file; do
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      line="${entry%%:*}"
      code="${entry#*:}"
      name="$(module_name "$code")"

      case "$name" in
      RoomPlan | ARKit | ModelIO)
        report "$file" "$line" "import $name is allowed only in Sources/HouseInfrastructure"
        ;;
      HouseInfrastructure)
        case "$file" in
        *View.swift | *Screen.swift)
          report "$file" "$line" "import HouseInfrastructure is not allowed in a view or screen"
          ;;
        esac
        ;;
      esac
    done < <(import_lines "$file")
  done < <(swift_files "$app_root")
}

check_imports_outside_app SwiftUI
check_app_imports

# Scope rules. The app is a scanner. It never imports a file, never sells
# anything, and never talks to a network.
check_forbidden_text() {
  local pattern="$1"
  local message="$2"
  shift 2
  local hit file rest line

  while IFS= read -r hit; do
    [[ -n "$hit" ]] || continue
    file="${hit%%:*}"
    rest="${hit#*:}"
    line="${rest%%:*}"
    report "$file" "$line" "$message"
  done < <(grep -rnE --include='*.swift' --include='*.plist' --include='*.yml' --include='*.entitlements' \
    --exclude-dir=.build --exclude-dir=.swiftpm "$pattern" "$@" 2>/dev/null || true)
}

scope_roots=("$app_root" "$sources_root" "$root/project.yml")

check_forbidden_text 'fileImporter|onOpenURL|UIDocumentPickerViewController|UIDocumentBrowserViewController|application\(_:open:' \
  "the app must not import files or open URLs" "${scope_roots[@]}"
check_forbidden_text 'CFBundleDocumentTypes|UTImportedTypeDeclarations|CFBundleURLTypes|LSSupportsOpeningDocumentsInPlace' \
  "the app must not declare document types or URL schemes" "${scope_roots[@]}"
check_forbidden_text 'Decodable|Codable|JSONDecoder|JSONSerialization' \
  "the export writers must not read house.json or any other export" "$sources_root/HouseExportFormats"
check_forbidden_text 'import[[:space:]]+(StoreKit|Network|CloudKit|AuthenticationServices|WebKit)|URLSession|NWConnection|URLRequest|SKPaymentQueue' \
  "the app must not contain payment, account, or network code" "${scope_roots[@]}"

if ((status != 0)); then
  exit 1
fi

echo "architecture check passed"
