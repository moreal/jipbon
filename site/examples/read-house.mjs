#!/usr/bin/env node
// house.json을 읽어 층마다 벽·문·창 개수와 가장 긴 벽을 출력한다. 의존성은 없다.
import { readFileSync } from "node:fs";

const [file] = process.argv.slice(2);
if (!file) {
	console.error("usage: node read-house.mjs <house.json>");
	process.exit(2);
}

const house = JSON.parse(readFileSync(file, "utf8"));
if (String(house.version ?? "").split(".")[0] !== "1") {
	console.error(`unsupported major version: ${house.version}`);
	process.exit(1);
}

for (const level of house.levels) {
	const countOf = (kind) =>
		level.openings.filter((opening) => opening.kind === kind).length;
	let longest = null;
	for (const wall of level.walls) {
		// wall.length는 벽 길이(미터)다. start와 end 거리를 다시 계산하지 않아도 된다.
		if (longest === null || wall.length > longest.length) longest = wall;
	}

	console.log(`level ${level.index} (${level.id})`);
	console.log(`  walls: ${level.walls.length}`);
	console.log(`  doors: ${countOf("door")}`);
	console.log(`  windows: ${countOf("window")}`);
	console.log(
		`  longest wall: ${longest ? `${longest.id} ${longest.length.toFixed(2)} m` : "none"}`,
	);
}
