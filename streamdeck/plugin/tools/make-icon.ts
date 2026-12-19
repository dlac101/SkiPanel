// Draws the plugin's marketplace icon (a white mountain on blue) as PNG, since Stream Deck needs PNG for it.
// bun tools/make-icon.ts  ->  com.dlac101.skipanel.sdPlugin/imgs/plugin.png and plugin@2x.png
import { writeFileSync } from "node:fs";
import { deflateSync } from "node:zlib";

const crcTable = Array.from({ length: 256 }, (_, n) => {
	let c = n;
	for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
	return c >>> 0;
});
const crc = (buf: Buffer) => {
	let c = 0xffffffff;
	for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
	return (c ^ 0xffffffff) >>> 0;
};
function chunk(type: string, data: Buffer): Buffer {
	const len = Buffer.alloc(4);
	len.writeUInt32BE(data.length);
	const td = Buffer.concat([Buffer.from(type), data]);
	const c = Buffer.alloc(4);
	c.writeUInt32BE(crc(td));
	return Buffer.concat([len, td, c]);
}

// Shapes in a 144x144 space, same as imgs/plugin.svg.
const mountain: [number, number][] = [[10, 122], [58, 34], [82, 78], [96, 56], [134, 122]];
function inside(x: number, y: number, poly: [number, number][]): boolean {
	let hit = false;
	for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
		const [xi, yi] = poly[i], [xj, yj] = poly[j];
		if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) hit = !hit;
	}
	return hit;
}
function inRoundRect(x: number, y: number, r: number): boolean {
	const cx = Math.min(Math.max(x, r), 144 - r), cy = Math.min(Math.max(y, r), 144 - r);
	return (x - cx) ** 2 + (y - cy) ** 2 <= r * r;
}

function png(size: number): Buffer {
	const ss = 4; // supersampling per axis
	const rows: Buffer[] = [];
	for (let py = 0; py < size; py++) {
		const row = Buffer.alloc(1 + size * 4);
		for (let px = 0; px < size; px++) {
			let r = 0, g = 0, b = 0, a = 0;
			for (let sy = 0; sy < ss; sy++)
				for (let sx = 0; sx < ss; sx++) {
					const x = ((px + (sx + 0.5) / ss) / size) * 144, y = ((py + (sy + 0.5) / ss) / size) * 144;
					if (!inRoundRect(x, y, 20)) continue;
					const white = inside(x, y, mountain);
					r += white ? 255 : 0x16; g += white ? 255 : 0x3a; b += white ? 255 : 0x5f; a += 255;
				}
			const n = ss * ss, o = 1 + px * 4;
			const cover = a / 255;
			row[o] = cover ? Math.round(r / cover) : 0;
			row[o + 1] = cover ? Math.round(g / cover) : 0;
			row[o + 2] = cover ? Math.round(b / cover) : 0;
			row[o + 3] = Math.round(a / n);
		}
		rows.push(row);
	}
	const ihdr = Buffer.alloc(13);
	ihdr.writeUInt32BE(size, 0);
	ihdr.writeUInt32BE(size, 4);
	ihdr[8] = 8; ihdr[9] = 6; // 8-bit RGBA
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", deflateSync(Buffer.concat(rows))), chunk("IEND", Buffer.alloc(0))]);
}

const out = new URL("../com.dlac101.skipanel.sdPlugin/imgs/", import.meta.url);
writeFileSync(new URL("plugin.png", out), png(256));
writeFileSync(new URL("plugin@2x.png", out), png(512));
console.log("Wrote plugin.png and plugin@2x.png");
