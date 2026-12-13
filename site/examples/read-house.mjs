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
		const length = Math.hypot(
			wall.end[0] - wall.start[0],
			wall.end[1] - wall.start[1],
		);
		if (longest === null || length > longest.length) longest = { wall, length };
	}

	console.log(`level ${level.index} (${level.id})`);
	console.log(`  walls: ${level.walls.length}`);
	console.log(`  doors: ${countOf("door")}`);
	console.log(`  windows: ${countOf("window")}`);
	console.log(
		`  longest wall: ${longest ? `${longest.wall.id} ${longest.length.toFixed(2)} m` : "none"}`,
	);
}
