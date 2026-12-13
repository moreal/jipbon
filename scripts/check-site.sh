#!/usr/bin/env bash
set -u

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
site="$root/site"
page="$site/index.html"
example="$site/examples/read-house.mjs"
fixture="$root/docs/interchange/examples/one-room.house.json"

fail() {
	printf 'site check failed: %s\n' "$1" >&2
	exit 1
}

command -v node >/dev/null || fail 'node is required to run the site check'

[[ -d "$site" ]] || fail 'missing site/'
[[ -f "$page" ]] || fail 'missing site/index.html'
[[ -f "$example" ]] || fail 'missing site/examples/read-house.mjs'
[[ -f "$fixture" ]] || fail 'missing docs/interchange/examples/one-room.house.json'

# QA-SITE-01: 사이트는 페이지 하나다.
pages=()
while IFS= read -r found; do
	pages+=("$found")
done < <(find "$site" -type f \( -name '*.html' -o -name '*.htm' \) -print | sort)

((${#pages[@]} == 1)) || fail "site/ must hold exactly one HTML file, found ${#pages[@]}"
[[ "${pages[0]}" == "$page" ]] || fail "the only HTML file under site/ must be site/index.html, found ${pages[0]#"$root/"}"

for id in use download integrate; do
	grep -Fq "id=\"$id\"" "$page" || fail "missing an element with id=\"$id\""
done

grep -Eq 'href="https://github\.com/moreal/jipbon/?"' "$page" ||
	fail 'missing a link to https://github.com/moreal/jipbon'

# QA-SITE-02: 외부 주소에서 아무것도 불러오지 않고, 스토어 링크도 두지 않는다.
if grep -rFq 'apps.apple.com' "$site"; then
	fail 'site/ must not reference apps.apple.com'
fi

# 페이지에서 뽑아낸 구조 검사는 node가 맡는다.
PAGE="$page" SITE="$site" EXAMPLE="$example" node - <<'NODE' || exit 1
const fs = require('node:fs');
const path = require('node:path');

const pagePath = process.env.PAGE;
const siteDir = process.env.SITE;
const examplePath = process.env.EXAMPLE;

function fail(reason) {
	process.stderr.write(`site check failed: ${reason}\n`);
	process.exit(1);
}

const html = fs.readFileSync(pagePath, 'utf8');
const isExternal = (value) => /^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|\/\/)/.test(value);

// <pre> 안쪽은 화면에 보이는 코드이므로 태그 해석에서 뺀다.
const markup = html.replace(/<pre\b[\s\S]*?<\/pre>/gi, '');

const tags = [];
for (const match of markup.matchAll(/<([a-zA-Z][\w:-]*)((?:[^>"']|"[^"]*"|'[^']*')*)\/?>/g)) {
	const attributes = {};
	for (const attribute of match[2].matchAll(/\s([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) {
		attributes[attribute[1].toLowerCase()] = attribute[2] ?? attribute[3] ?? '';
	}
	tags.push({ name: match[1].toLowerCase(), attributes });
}

const iconLinks = [];
const localReferences = [];

for (const { name, attributes } of tags) {
	const rel = (attributes.rel || '').toLowerCase();
	const tokens = rel.split(/\s+/).filter(Boolean);
	const isLink = name === 'link';
	const loadsResource = isLink && tokens.some((token) => ['stylesheet', 'preload', 'modulepreload', 'manifest', 'font'].includes(token) || token === 'icon' || token.endsWith('-icon'));

	if (attributes.src && isExternal(attributes.src)) {
		fail(`<${name} src="${attributes.src}"> loads from another origin`);
	}

	if (loadsResource && isExternal(attributes.href || '')) {
		fail(`<link rel="${rel}" href="${attributes.href}"> loads from another origin`);
	}

	if (isLink && tokens.some((token) => token === 'icon' || token.endsWith('-icon'))) {
		iconLinks.push((attributes.href || '').trim());
	}

	for (const attributeName of ['href', 'src']) {
		const value = (attributes[attributeName] || '').trim();
		if (value === '' || value.startsWith('#') || isExternal(value)) continue;
		localReferences.push({ tag: name, attribute: attributeName, value });
	}
}

const resolveLocal = (value) => {
	const [withoutQuery] = value.split(/[?#]/);
	if (withoutQuery === '') return null;
	let decoded = withoutQuery;
	try {
		decoded = decodeURIComponent(withoutQuery);
	} catch {
		decoded = withoutQuery;
	}
	return path.resolve(siteDir, decoded);
};

// QA-SITE-01: 파비콘 선언과 아이콘 파일.
if (iconLinks.length === 0) fail('missing a favicon declaration');
for (const href of iconLinks) {
	if (isExternal(href)) fail(`favicon ${href} loads from another origin`);
	const target = resolveLocal(href);
	if (target === null || !fs.existsSync(target)) fail(`favicon ${href} does not exist under site/`);
}

// QA-SITE-01: 로컬 href와 src는 모두 실제 파일을 가리킨다.
for (const reference of localReferences) {
	const target = resolveLocal(reference.value);
	if (target === null) continue;
	if (!fs.existsSync(target)) {
		fail(`<${reference.tag} ${reference.attribute}="${reference.value}"> points at a file that does not exist`);
	}
}

// QA-SITE-02: 스타일·글꼴·이미지도 다른 출처에서 불러오지 않는다.
function styleSheets(directory) {
	const found = [];
	for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
		const full = path.join(directory, entry.name);
		if (entry.isDirectory()) found.push(...styleSheets(full));
		else if (entry.name.endsWith('.css')) found.push(full);
	}
	return found;
}

const sources = [{ name: 'site/index.html', text: markup }];
for (const file of styleSheets(siteDir)) {
	sources.push({ name: path.relative(process.cwd(), file), text: fs.readFileSync(file, 'utf8') });
}

for (const source of sources) {
	for (const match of source.text.matchAll(/url\(\s*(?:"([^"]*)"|'([^']*)'|([^)'"\s]+))\s*\)/g)) {
		const target = match[1] ?? match[2] ?? match[3] ?? '';
		if (isExternal(target)) fail(`${source.name} loads ${target} from another origin`);
	}
	for (const match of source.text.matchAll(/@import\s+(?:url\(\s*)?(?:"([^"]*)"|'([^']*)')/g)) {
		const target = match[1] ?? match[2] ?? '';
		if (isExternal(target)) fail(`${source.name} imports ${target} from another origin`);
	}
}

// QA-SITE-03: 코드 블록은 예제 파일과 같다.
function unescapeHtml(text) {
	return text
		.replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(Number(code)))
		.replace(/&#[xX]([0-9a-fA-F]+);/g, (_, code) => String.fromCodePoint(parseInt(code, 16)))
		.replace(/&lt;/g, '<')
		.replace(/&gt;/g, '>')
		.replace(/&quot;/g, '"')
		.replace(/&apos;/g, "'")
		.replace(/&nbsp;/g, '\u00a0')
		.replace(/&amp;/g, '&');
}

const block = html.match(/<pre\b[^>]*\bid="read-house"[^>]*>([\s\S]*?)<\/pre>/i);
if (!block) fail('missing a <pre id="read-house"> code block');

const blockText = unescapeHtml(block[1].replace(/<[^>]*>/g, '')).replace(/^\n/, '').replace(/\s+$/, '');
const exampleText = fs.readFileSync(examplePath, 'utf8').replace(/\s+$/, '');
if (blockText !== exampleText) {
	fail('the code block with id="read-house" does not match site/examples/read-house.mjs');
}
NODE

# QA-SITE-03: 예제는 한 방 문서에서 벽 4개, 문 2개를 보고한다.
example_output="$(cd "$root" && node site/examples/read-house.mjs docs/interchange/examples/one-room.house.json 2>&1)" ||
	fail "site/examples/read-house.mjs failed on the one-room example: $example_output"

printf '%s\n' "$example_output" | grep -Fq 'walls: 4' ||
	fail "the one-room example must report 'walls: 4', got: $example_output"
printf '%s\n' "$example_output" | grep -Fq 'doors: 2' ||
	fail "the one-room example must report 'doors: 2', got: $example_output"

printf 'site check passed\n'
