Add-Type -AssemblyName System.Drawing

$inDir  = "D:\APP\AGY_Workspace\desk-pet\sprites_v2"
$outDir = "D:\APP\AGY_Workspace\desk-pet\sprites_v3"
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Drawing;
using System.Drawing.Imaging;

public static class CleanSpriteAnim {
    // 零裂缝尾巴摆动：尾巴根部深深埋在身体后面（先画旋转尾巴，再盖上完整身体！）
    public static Bitmap RotateTailSeamless(Bitmap src, double angleDeg, double tailCutXRatio, double tailTopYRatio, double tailBottomYRatio) {
        int w = src.Width;
        int h = src.Height;
        int cutX = (int)(w * tailCutXRatio);
        int topY = (int)(h * tailTopYRatio);
        int botY = (int)(h * tailBottomYRatio);

        if (Math.Abs(angleDeg) < 0.01) {
            var copy = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(copy)) {
                g.Clear(Color.Transparent);
                g.DrawImage(src, 0, 0, w, h);
            }
            return copy;
        }

        // 1. 提取尾巴（仅在腰臀高度 y >= 62% 才向身体内延伸重叠，上半段严格 x >= cutX 绝不蹭到脸颊！）
        int overlap = Math.Max(14, (int)(w * 0.05));
        int extX0 = Math.Max(0, cutX - overlap);
        int hipY  = (int)(h * 0.62);
        var tailLayer = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        for (int y = topY; y < botY; y++) {
            int startX = (y >= hipY) ? extX0 : cutX;
            for (int x = startX; x < w; x++) {
                Color c = src.GetPixel(x, y);
                if (c.A > 0) {
                    tailLayer.SetPixel(x, y, c);
                }
            }
        }

        // 2. 提取纯净身体（只移除右侧纯外延尾巴 x >= cutX && y in [topY, botY)）
        var bodyLayer = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (x >= cutX && y >= topY && y < botY) continue;
                Color c = src.GetPixel(x, y);
                if (c.A > 0) bodyLayer.SetPixel(x, y, c);
            }
        }

        // 3. 合成：底层画绕根部旋转的尾巴，上层盖完整身体 -> 100% 零裂缝、零黑边！
        var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        float pivotX = cutX - 4;
        float pivotY = (int)(h * 0.78);

        using (var g = Graphics.FromImage(dst)) {
            g.Clear(Color.Transparent);
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half;

            var state = g.Save();
            g.TranslateTransform(pivotX, pivotY);
            g.RotateTransform((float)angleDeg);
            g.TranslateTransform(-pivotX, -pivotY);
            g.DrawImage(tailLayer, 0, 0, w, h);
            g.Restore(state);

            // 身体盖在最上面，把尾巴根部严丝合缝压住
            g.DrawImage(bodyLayer, 0, 0, w, h);
        }

        tailLayer.Dispose();
        bodyLayer.Dispose();
        return dst;
    }

    // 稳坐双爪交替敲键盘：头、胸口、身子、键盘 100% 原封不动，只让两只小白爪上下交替拍键盘！
    public static Bitmap MakeCleanTypingAlt(Bitmap src, bool isWorking) {
        int w = src.Width;
        int h = src.Height;
        var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst)) {
            g.Clear(Color.Transparent);
            g.DrawImage(src, 0, 0, w, h);
        }

        int shift = Math.Max(8, (int)(h * 0.042));
        Color darkFur = Color.FromArgb(255, 51, 55, 68);
        Color keyWhite = Color.FromArgb(255, 250, 240, 246);

        if (!isWorking) {
            // typing 原图：左爪在上方 (x: 19%..36%, y: 63%..76%)，右爪在键盘上 (x: 47%..58%, y: 74%..84%)
            // 制作交替帧：左爪向下压到键盘，右爪向上抬起！身子胸口键盘完全不翻转不扭动！
            int lx0 = (int)(w * 0.19), lx1 = (int)(w * 0.36);
            int ly0 = (int)(h * 0.63), ly1 = (int)(h * 0.76);
            int rx0 = (int)(w * 0.46), rx1 = (int)(w * 0.59);
            int ry0 = (int)(h * 0.73), ry1 = (int)(h * 0.84);

            var leftPaw  = new Bitmap(lx1 - lx0 + 1, ly1 - ly0 + 1, PixelFormat.Format32bppArgb);
            var rightPaw = new Bitmap(rx1 - rx0 + 1, ry1 - ry0 + 1, PixelFormat.Format32bppArgb);

            for (int y = ly0; y <= ly1; y++) {
                for (int x = lx0; x <= lx1; x++) {
                    Color c = src.GetPixel(x, y);
                    // 只提取小白爪及紧邻描边
                    bool isPaw = (c.A > 0) && ((c.R > 190 && c.G > 180 && c.B > 165) || (c.R < 38 && c.G < 38 && c.B < 48));
                    if (isPaw) {
                        leftPaw.SetPixel(x - lx0, y - ly0, c);
                        dst.SetPixel(x, y, darkFur);
                    }
                }
            }
            for (int y = ry0; y <= ry1; y++) {
                for (int x = rx0; x <= rx1; x++) {
                    Color c = src.GetPixel(x, y);
                    bool isPaw = (c.A > 0) && ((c.R > 190 && c.G > 180 && c.B > 165) || (c.R < 38 && c.G < 38 && c.B < 48));
                    if (isPaw) {
                        rightPaw.SetPixel(x - rx0, y - ry0, c);
                        dst.SetPixel(x, y, (y > (int)(h * 0.79)) ? keyWhite : darkFur);
                    }
                }
            }

            using (var g = Graphics.FromImage(dst)) {
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                g.DrawImage(leftPaw, lx0, ly0 + shift);
                g.DrawImage(rightPaw, rx0, ry0 - shift);
            }
            leftPaw.Dispose();
            rightPaw.Dispose();
        } else {
            // working 原图：两只小白爪齐齐在键盘上，交替把左爪微抬/右爪微抬
            int rx0 = (int)(w * 0.45), rx1 = (int)(w * 0.61);
            int ry0 = (int)(h * 0.71), ry1 = (int)(h * 0.82);
            var rightPaw = new Bitmap(rx1 - rx0 + 1, ry1 - ry0 + 1, PixelFormat.Format32bppArgb);
            for (int y = ry0; y <= ry1; y++) {
                for (int x = rx0; x <= rx1; x++) {
                    Color c = src.GetPixel(x, y);
                    bool isPaw = (c.A > 0) && ((c.R > 190 && c.G > 180 && c.B > 165) || (c.R < 38 && c.G < 38 && c.B < 48));
                    if (isPaw) {
                        rightPaw.SetPixel(x - rx0, y - ry0, c);
                        dst.SetPixel(x, y, (y > (int)(h * 0.78)) ? keyWhite : darkFur);
                    }
                }
            }
            using (var g = Graphics.FromImage(dst)) {
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                g.DrawImage(rightPaw, rx0, ry0 - shift);
            }
            rightPaw.Dispose();
        }
        return dst;
    }

    // 键盘按键轻闪
    public static void AddKeyGlow(Bitmap bmp, int variant) {
        int w = bmp.Width;
        int h = bmp.Height;
        int ks = Math.Max(4, w / 36);
        int ky = (int)(h * 0.86);
        int kx1 = (variant == 0) ? (int)(w * 0.24) : (int)(w * 0.48);
        int kx2 = (variant == 0) ? (int)(w * 0.54) : (int)(w * 0.32);
        using (var g = Graphics.FromImage(bmp)) {
            using (var b1 = new SolidBrush(Color.FromArgb(225, 255, 118, 162)))
            using (var b2 = new SolidBrush(Color.FromArgb(220, 125, 208, 255))) {
                g.FillRectangle(b1, kx1, ky, ks, ks);
                g.FillRectangle(b2, kx2, ky + ks / 2, ks, ks);
            }
        }
    }

    // idle 自然眨眼帧
    public static Bitmap MakeBlinkFrame(Bitmap src) {
        int w = src.Width;
        int h = src.Height;
        var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(dst)) {
            g.Clear(Color.Transparent);
            g.DrawImage(src, 0, 0, w, h);
        }
        int y0 = (int)(h * 0.28), y1 = (int)(h * 0.50);
        int x0 = (int)(w * 0.16), x1 = (int)(w * 0.68);
        Color furColor = Color.FromArgb(255, 58, 63, 76);
        Color lidColor = Color.FromArgb(255, 26, 24, 34);

        int eyeMinY = y1, eyeMaxY = y0;
        for (int y = y0; y <= y1; y++) {
            for (int x = x0; x <= x1; x++) {
                Color c = src.GetPixel(x, y);
                bool isEye = (c.A > 200) && (
                    (c.R > 120 && c.G > 60 && c.B < 95 && (c.R - c.B) > 45) ||
                    (c.R > 220 && c.G > 210 && c.B > 195 && y > (int)(h * 0.34))
                );
                if (isEye) {
                    if (y < eyeMinY) eyeMinY = y;
                    if (y > eyeMaxY) eyeMaxY = y;
                }
            }
        }
        int lidY = (eyeMinY + eyeMaxY * 2) / 3;
        int lidThick = Math.Max(3, h / 46);
        for (int y = y0; y <= y1; y++) {
            for (int x = x0; x <= x1; x++) {
                Color c = src.GetPixel(x, y);
                bool isEye = (c.A > 200) && (
                    (c.R > 110 && c.G > 55 && c.B < 95 && (c.R - c.B) > 40) ||
                    (c.R > 215 && c.G > 205 && c.B > 185 && y > (int)(h * 0.34))
                );
                if (isEye) {
                    dst.SetPixel(x, y, (Math.Abs(y - lidY) <= lidThick / 2) ? lidColor : furColor);
                }
            }
        }
        return dst;
    }
}
"@

# 精准包住完整尾尖、避开脸颊、typing/working 避开底部键盘右角
$tailConfigs = @{
    idle    = @{ x = 0.72; y = 0.47; b = 0.90 }
    typing  = @{ x = 0.78; y = 0.47; b = 0.84 }
    working = @{ x = 0.78; y = 0.47; b = 0.84 }
    happy   = @{ x = 0.73; y = 0.49; b = 0.92 }
    sleep   = @{ x = 0.78; y = 0.44; b = 0.92 }
    qaq     = @{ x = 0.74; y = 0.47; b = 0.92 }
    hungry  = @{ x = 0.73; y = 0.49; b = 0.92 }
    cool    = @{ x = 0.73; y = 0.49; b = 0.92 }
}

foreach ($pose in $tailConfigs.Keys) {
    $srcPath = Join-Path $inDir "$pose.png"
    if (-not (Test-Path $srcPath)) { continue }
    $srcBmp = [System.Drawing.Bitmap]::new($srcPath)
    $cfg = $tailConfigs[$pose]

    # 3 帧自然大幅摇尾：-13° / 0° / +14°
    $angles = @(-13.0, 0.0, 14.0)
    for ($i = 0; $i -lt 3; $i++) {
        $f = [CleanSpriteAnim]::RotateTailSeamless($srcBmp, $angles[$i], $cfg.x, $cfg.y, $cfg.b)
        if ($pose -eq "typing" -or $pose -eq "working") {
            $p0 = [System.Drawing.Bitmap]::new($f)
            [CleanSpriteAnim]::AddKeyGlow($p0, 0)
            $p0.Save((Join-Path $outDir "${pose}_p0_t${i}.png"), [System.Drawing.Imaging.ImageFormat]::Png)
            $p0.Dispose()

            $p1 = [CleanSpriteAnim]::MakeCleanTypingAlt($f, ($pose -eq "working"))
            [CleanSpriteAnim]::AddKeyGlow($p1, 1)
            $p1.Save((Join-Path $outDir "${pose}_p1_t${i}.png"), [System.Drawing.Imaging.ImageFormat]::Png)
            $p1.Dispose()
        } else {
            $f.Save((Join-Path $outDir "${pose}_t${i}.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        }
        $f.Dispose()
    }

    if ($pose -eq "idle") {
        $blink = [CleanSpriteAnim]::MakeBlinkFrame($srcBmp)
        $blink.Save((Join-Path $outDir "idle_blink.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        $blink.Dispose()
    }

    $srcBmp.Dispose()
}

Write-Output "CLEAN_ANIM_DONE"
