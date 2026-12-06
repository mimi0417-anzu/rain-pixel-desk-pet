Add-Type -AssemblyName System.Drawing

$origDir = "D:\APP\AGY_Workspace\desk-pet\originals"
$outDir  = "D:\APP\AGY_Workspace\desk-pet\sprites_v2"
New-Item -ItemType Directory -Path $origDir -Force | Out-Null
New-Item -ItemType Directory -Path $outDir  -Force | Out-Null

# 1. 原封不动珍藏三张原图
$srcKeep   = "C:\Users\31145\.gemini\antigravity\brain\284339ac-3ada-4331-9906-060f3cf66860\chibi_puppy_mascot_sheet_1796557564794.jpg"
$srcBase   = "C:\Users\31145\.gemini\antigravity\brain\284339ac-3ada-4331-9906-060f3cf66860\puppy_mascot_pixel_sprite_sheet_1796557744659.jpg"
$srcExpand = "C:\Users\31145\.gemini\antigravity\brain\284339ac-3ada-4331-9906-060f3cf66860\puppy_mascot_pixel_sprite_sheet_expansion_v2_1796558315166.jpg"

Copy-Item $srcKeep   (Join-Path $origDir "puppy_q_style_original.jpg") -Force
Copy-Item $srcBase   (Join-Path $origDir "puppy_pixel_front_base_original.jpg") -Force
Copy-Item $srcExpand (Join-Path $origDir "puppy_pixel_front_expand_original.jpg") -Force

# 2. C# 高速 BFS 外边界泛洪抠透明底（绝不抠穿内部白毛/饭团/键盘）
Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;

public static class PixelCutout {
    private static bool IsBgLike(Color c, Color bg, int tol) {
        int dr = Math.Abs(c.R - bg.R);
        int dg = Math.Abs(c.G - bg.G);
        int db = Math.Abs(c.B - bg.B);
        return (dr <= tol && dg <= tol && db <= tol) && (c.R > 215 && c.G > 205 && c.B > 205);
    }

    public static void CutSheet(string srcPath, string[] names, string outDir) {
        using (var src = new Bitmap(srcPath)) {
            int hw = src.Width / 2;
            int hh = src.Height / 2;
            int[,] boxes = new int[,] {
                { 0,  0,  hw, hh },
                { hw, 0,  src.Width - hw, hh },
                { 0,  hh, hw, src.Height - hh },
                { hw, hh, src.Width - hw, src.Height - hh }
            };

            for (int idx = 0; idx < 4; idx++) {
                int bx = boxes[idx, 0], by = boxes[idx, 1], bw = boxes[idx, 2], bh = boxes[idx, 3];
                using (var cell = new Bitmap(bw, bh, PixelFormat.Format32bppArgb)) {
                    using (var g = Graphics.FromImage(cell)) {
                        g.DrawImage(src, new Rectangle(0, 0, bw, bh), new Rectangle(bx, by, bw, bh), GraphicsUnit.Pixel);
                    }

                    Color bg = cell.GetPixel(2, 2);
                    bool[,] visited = new bool[bw, bh];
                    var q = new Queue<int>();

                    Action<int, int> tryPush = (x, y) => {
                        if (x < 0 || y < 0 || x >= bw || y >= bh || visited[x, y]) return;
                        Color c = cell.GetPixel(x, y);
                        if (IsBgLike(c, bg, 34)) {
                            visited[x, y] = true;
                            q.Enqueue((y << 16) | x);
                        }
                    };

                    for (int x = 0; x < bw; x++) { tryPush(x, 0); tryPush(x, bh - 1); }
                    for (int y = 0; y < bh; y++) { tryPush(0, y); tryPush(bw - 1, y); }

                    while (q.Count > 0) {
                        int v = q.Dequeue();
                        int cx = v & 0xFFFF;
                        int cy = v >> 16;
                        cell.SetPixel(cx, cy, Color.FromArgb(0, 0, 0, 0));
                        tryPush(cx + 1, cy);
                        tryPush(cx - 1, cy);
                        tryPush(cx, cy + 1);
                        tryPush(cx, cy - 1);
                    }

                    // 清理 1px 极浅色半透明抗锯齿残边（只处理紧邻透明的浅色像素）
                    var fringe = new List<int>();
                    for (int y = 1; y < bh - 1; y++) {
                        for (int x = 1; x < bw - 1; x++) {
                            Color c = cell.GetPixel(x, y);
                            if (c.A == 0) continue;
                            bool nearTrans = (cell.GetPixel(x-1,y).A == 0 || cell.GetPixel(x+1,y).A == 0 || cell.GetPixel(x,y-1).A == 0 || cell.GetPixel(x,y+1).A == 0);
                            if (nearTrans && c.R > 205 && c.G > 195 && c.B > 195) {
                                fringe.Add((y << 16) | x);
                            }
                        }
                    }
                    foreach (int v in fringe) {
                        cell.SetPixel(v & 0xFFFF, v >> 16, Color.FromArgb(0, 0, 0, 0));
                    }

                    // 找紧致非透明包围盒
                    int minX = bw, minY = bh, maxX = -1, maxY = -1;
                    for (int y = 0; y < bh; y++) {
                        for (int x = 0; x < bw; x++) {
                            if (cell.GetPixel(x, y).A > 0) {
                                if (x < minX) minX = x;
                                if (y < minY) minY = y;
                                if (x > maxX) maxX = x;
                                if (y > maxY) maxY = y;
                            }
                        }
                    }

                    int cw = Math.Max(1, maxX - minX + 1);
                    int ch = Math.Max(1, maxY - minY + 1);
                    int side = Math.Max(cw, ch) + 8;

                    using (var finalBmp = new Bitmap(side, side, PixelFormat.Format32bppArgb)) {
                        using (var fg = Graphics.FromImage(finalBmp)) {
                            fg.Clear(Color.Transparent);
                            int ox = (side - cw) / 2;
                            int oy = side - ch - 4; // 底部对齐，切动作不上下乱跳！
                            fg.DrawImage(cell, new Rectangle(ox, oy, cw, ch), new Rectangle(minX, minY, cw, ch), GraphicsUnit.Pixel);
                        }
                        finalBmp.Save(System.IO.Path.Combine(outDir, names[idx] + ".png"), ImageFormat.Png);
                    }
                }
            }
        }
    }

    public static void BuildCheckerPreview(string outDir, string[] names, string previewPath) {
        int tile = 110;
        int cols = 4;
        int rows = 2;
        int w = cols * tile;
        int h = rows * tile;
        using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(bmp)) {
                // 棋盘格底纹直观检查透明抠图是否干净
                for (int y = 0; y < h; y += 10) {
                    for (int x = 0; x < w; x += 10) {
                        var brush = (((x / 10) + (y / 10)) % 2 == 0) ? Brushes.WhiteSmoke : Brushes.Gainsboro;
                        g.FillRectangle(brush, x, y, 10, 10);
                    }
                }
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                for (int i = 0; i < names.Length; i++) {
                    string fp = System.IO.Path.Combine(outDir, names[i] + ".png");
                    if (!System.IO.File.Exists(fp)) continue;
                    using (var sp = new Bitmap(fp)) {
                        int col = i % cols;
                        int row = i / cols;
                        g.DrawImage(sp, new Rectangle(col * tile + 10, row * tile + 10, tile - 20, tile - 20));
                    }
                }
            }
            bmp.Save(previewPath, ImageFormat.Png);
        }
    }
}
"@

[PixelCutout]::CutSheet($srcBase,   @("idle", "typing", "working", "happy"), $outDir)
[PixelCutout]::CutSheet($srcExpand, @("sleep", "qaq", "hungry", "cool"),     $outDir)
[PixelCutout]::BuildCheckerPreview($outDir, @("idle","typing","working","happy","sleep","qaq","hungry","cool"), "D:\APP\AGY_Workspace\desk-pet\cutout-check.png")
Write-Output "CUTOUT_DONE: 8 sprites ready"
