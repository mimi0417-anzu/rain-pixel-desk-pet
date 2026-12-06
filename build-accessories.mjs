import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const OUT_DIR = "D:\\APP\\AGY_Workspace\\desk-pet\\accessories";
fs.mkdirSync(OUT_DIR, { recursive: true });

const PAL = {
  ".": [0, 0, 0, 0],
  "O": [42, 26, 36, 255],      // 深紫棕柔和像素描边
  "P": [255, 142, 176, 255],   // 樱花粉
  "L": [255, 198, 218, 255],   // 浅奶粉高光
  "R": [232, 86, 134, 255],    // 玫瑰深粉
  "W": [255, 252, 248, 255],   // 奶白高光
  "G": [255, 212, 82, 255],    // 欧皇亮金
  "Y": [255, 242, 168, 255],   // 淡金高光
  "D": [204, 144, 34, 255],    // 暗金阴影
  "E": [116, 214, 108, 255],   // 嫩芽绿
  "F": [64, 158, 72, 255],     // 嫩芽深绿
  "B": [126, 210, 255, 255],   // 宝石蓝点缀
  "H": [255, 232, 118, 235]    // 天使光环柔和金
};

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (c & 1 ? 0xedb88320 : 0);
  }
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, "ascii");
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
  return Buffer.concat([len, t, data, crc]);
}
function encodePng(w, h, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6;
  const stride = w * 4;
  const raw = Buffer.alloc((stride + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0;
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([sig, chunk("IHDR", ihdr), chunk("IDAT", idat), chunk("IEND", Buffer.alloc(0))]);
}

function saveGrid(name, rows, scale = 4) {
  const h = rows.length;
  const w = Math.max(...rows.map((r) => r.length));
  const outW = w * scale;
  const outH = h * scale;
  const buf = Buffer.alloc(outW * outH * 4);
  for (let y = 0; y < h; y++) {
    const r = rows[y].padEnd(w, ".");
    for (let x = 0; x < w; x++) {
      const c = PAL[r[x]] || PAL["."];
      for (let sy = 0; sy < scale; sy++) {
        for (let sx = 0; sx < scale; sx++) {
          const i = ((y * scale + sy) * outW + (x * scale + sx)) * 4;
          buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = c[3];
        }
      }
    }
  }
  fs.writeFileSync(path.join(OUT_DIR, `${name}.png`), encodePng(outW, outH, buf));
}

// 1. 樱花粉蝴蝶结 (11x7)
saveGrid("hat_bow", [
  ".OO.....OO.",
  "OLLO.O.OLLO",
  "OLPPOPOPPLO",
  "OPPRORORPPO",
  "OORPOPOPROO",
  ".OO.OOO.OO.",
  "...OP.PO..."
]);

// 2. 金色欧皇小皇冠 (11x7)
saveGrid("hat_crown", [
  "O....O....O",
  "OY..OYO..YO",
  "OGOOYGYOOGO",
  "OGGYGBGYGGO",
  "OGGGGGGGGGO",
  "ODDDDDDDDDO",
  ".OOOOOOOOO."
]);

// 3. 耳边小樱花 (9x9)
saveGrid("hat_sakura", [
  "...OOO...",
  "..OLLLO..",
  ".OOLPLOO.",
  "OLLOPLLLO",
  "OLPPYPPPO",
  "OLLOPLLLO",
  ".OOLPLOO.",
  "..OPRPO..",
  "...OOO..."
]);

// 4. 头顶呆萌小嫩芽 (9x8)
saveGrid("hat_sprout", [
  ".OO...OO.",
  "OEFO.OFEO",
  "OEEFOFEEO",
  ".OEEOEEO.",
  "...OFO...",
  "....O....",
  "....O....",
  "...OOO..."
]);

// 5. 天使金色小光环 (13x5)
saveGrid("hat_halo", [
  "...OOOOOOO...",
  ".OOHYYYYYHOO.",
  "OHY..OOO..YHO",
  ".OOHGGGGGHOO.",
  "...OOOOOOO..."
]);

// 6. 玫瑰粉小领结 (9x5)
saveGrid("neck_bowtie", [
  "OO.....OO",
  "OLPOOOPLO",
  "OPPRRRPPO",
  "OORPOPROO",
  "OO..O..OO"
]);

// 7. 飘浮像素小爱心 (9x8)
saveGrid("fx_heart", [
  ".OO...OO.",
  "OLLO.OPPO",
  "OLPPOPPPO",
  "OPPPPPPRO",
  ".OPPPPRO.",
  "..OPPRO..",
  "...ORO...",
  "....O...."
]);

// 8. 闪亮像素小星星 (9x9)
saveGrid("fx_star", [
  "....O....",
  "...OYO...",
  "...OGO...",
  "OOOGYGOOO",
  "OYGYWYGYO",
  "OOOGYGOOO",
  "...OGO...",
  "...OYO...",
  "....O...."
]);

console.log("Generated 8 pixel accessories");
