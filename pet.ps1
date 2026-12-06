Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# 单实例互斥锁
$createdNew = $false
$script:Mutex = New-Object System.Threading.Mutex($true, "Global\RainPixelDeskPetV3Mutex", [ref]$createdNew)
if (-not $createdNew) {
    exit 0
}

# Win32 API：鼠标坐标 + 前台窗口与位置检测（零注入，100% 官方合规）
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class PetWin32V3 {
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    [DllImport("user32.dll")]
    public static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindow(IntPtr hWnd);

    public static string GetTitle(IntPtr hWnd) {
        var sb = new StringBuilder(256);
        GetWindowText(hWnd, sb, sb.Capacity);
        return sb.ToString();
    }
}
"@

$script:BaseDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:SpriteDir  = Join-Path $script:BaseDir "sprites_v3"
$script:AccDir     = Join-Path $script:BaseDir "accessories"
$script:StatePath  = Join-Path $script:BaseDir "state.json"
$script:QuotesPath = Join-Path $script:BaseDir "quotes.json"
$script:ConfigPath = Join-Path $script:BaseDir "dock-config.json"

function Read-JsonUtf8($path) {
    if (-not (Test-Path $path)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        return ($raw | ConvertFrom-Json)
    } catch {
        return $null
    }
}

$script:Quotes = Read-JsonUtf8 $script:QuotesPath
$script:Rng = New-Object System.Random

function Pick-Quote($category, $fallback) {
    if ($null -ne $script:Quotes -and $null -ne $script:Quotes.$category) {
        $arr = @($script:Quotes.$category)
        if ($arr.Count -gt 0) {
            return $arr[$script:Rng.Next(0, $arr.Count)]
        }
    }
    return $fallback
}

function Load-Bmp([string]$fp) {
    if (-not (Test-Path $fp)) { return $null }
    $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
    $bmp.BeginInit()
    $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $bmp.UriSource = New-Object System.Uri($fp)
    $bmp.EndInit()
    $bmp.Freeze()
    return $bmp
}

# 预加载全部 31 帧多态像素精灵
$script:Frames = @{}
Get-ChildItem -Path $script:SpriteDir -Filter "*.png" | ForEach-Object {
    $key = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
    $script:Frames[$key] = Load-Bmp $_.FullName
}

# 预加载全部 8 款像素配饰
$script:AccBmps = @{}
Get-ChildItem -Path $script:AccDir -Filter "*.png" | ForEach-Object {
    $key = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
    $script:AccBmps[$key] = Load-Bmp $_.FullName
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="RainPixelPet"
        Width="226" Height="174"
        WindowStyle="None"
        AllowsTransparency="True"
        Background="Transparent"
        Topmost="True"
        ShowInTaskbar="False"
        ResizeMode="NoResize">
    <Grid Background="Transparent">
        <Canvas Width="226" Height="174">
            <!-- 迷你奶霜樱花粉气泡（点击穿透） -->
            <Grid x:Name="BubbleContainer" Canvas.Left="8" Canvas.Top="4" Width="210" Opacity="0" IsHitTestVisible="False">
                <StackPanel HorizontalAlignment="Center">
                    <Border Background="#F8FFFDFC" BorderBrush="#EFA9BE" BorderThickness="1.4" CornerRadius="10" Padding="9,5,9,5" MaxWidth="206">
                        <Border.Effect>
                            <DropShadowEffect Color="#C97E96" BlurRadius="8" ShadowDepth="1.5" Opacity="0.22"/>
                        </Border.Effect>
                        <TextBlock x:Name="BubbleText"
                                   Text=""
                                   FontFamily="Microsoft YaHei UI"
                                   FontSize="11"
                                   FontWeight="SemiBold"
                                   Foreground="#3A2D35"
                                   TextWrapping="Wrap"
                                   TextAlignment="Center"
                                   LineHeight="15"/>
                    </Border>
                    <Polygon Points="0,0 10,0 5,5" Fill="#F8FFFDFC" Stroke="#EFA9BE" StrokeThickness="1.1" HorizontalAlignment="Center" Margin="0,-1,0,0"/>
                </StackPanel>
            </Grid>

            <!-- 像素小黑狗 + 活体细节特效 + 换装间叠加层（同坐标系严格对齐，自动随尺寸等比缩放！） -->
            <Border x:Name="PetHitBox" Canvas.Left="63" Canvas.Top="70" Width="100" Height="100" Background="Transparent" Cursor="Hand">
                <Border.RenderTransform>
                    <TransformGroup>
                        <ScaleTransform x:Name="PetScale" ScaleX="1" ScaleY="1" CenterX="50" CenterY="96"/>
                        <RotateTransform x:Name="PetTilt" Angle="0" CenterX="50" CenterY="96"/>
                        <TranslateTransform x:Name="PetFloat" X="0" Y="0"/>
                    </TransformGroup>
                </Border.RenderTransform>

                <!-- 使用 Viewbox 100x100 内部基准坐标系，让所有配饰与鼻涕泡/口水/泪珠在 56/72/92 三档体型下 100% 严丝合缝！ -->
                <Viewbox x:Name="PetViewbox" Width="72" Height="72" Stretch="Uniform" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,4">
                    <Canvas Width="100" Height="100">
                        <!-- 主体像素小狗 -->
                        <Image x:Name="PetImage" Width="100" Height="100" Stretch="Uniform" RenderOptions.BitmapScalingMode="NearestNeighbor" SnapsToDevicePixels="True"/>

                        <!-- 活体细节 1：睡觉鼻涕泡（sleep） -->
                        <Canvas x:Name="SnotGroup" Canvas.Left="44" Canvas.Top="64" Visibility="Collapsed" IsHitTestVisible="False">
                            <Canvas.RenderTransform>
                                <ScaleTransform x:Name="SnotScale" ScaleX="1" ScaleY="1" CenterX="3" CenterY="3"/>
                            </Canvas.RenderTransform>
                            <Ellipse Width="12" Height="11" Fill="#88BFE8FF" Stroke="#62A8DB" StrokeThickness="1.4"/>
                            <Rectangle Canvas.Left="3" Canvas.Top="2" Width="3" Height="3" Fill="#FFFFFF" Opacity="0.9"/>
                        </Canvas>

                        <!-- 活体细节 2：馋嘴流口水（hungry） -->
                        <Canvas x:Name="DroolGroup" Canvas.Left="46" Canvas.Top="56" Visibility="Collapsed" IsHitTestVisible="False">
                            <Rectangle x:Name="DroolBar" Width="3.5" Height="9" RadiusX="1.5" RadiusY="1.5" Fill="#B8DDF8FF" Stroke="#7AC4E8" StrokeThickness="0.8"/>
                            <Ellipse x:Name="DroolDrop" Canvas.Left="-0.5" Canvas.Top="8" Width="4.5" Height="4.5" Fill="#DDF4FFFF" Stroke="#7AC4E8" StrokeThickness="0.8"/>
                        </Canvas>

                        <!-- 活体细节 3：委屈滑落小泪珠（qaq） -->
                        <Canvas x:Name="TearGroup" Visibility="Collapsed" IsHitTestVisible="False">
                            <Rectangle x:Name="TearLeft"  Canvas.Left="28" Canvas.Top="45" Width="3.8" Height="4.8" Fill="#8CD8FF" Stroke="#4CAEE6" StrokeThickness="0.7"/>
                            <Rectangle x:Name="TearRight" Canvas.Left="54" Canvas.Top="45" Width="3.8" Height="4.8" Fill="#8CD8FF" Stroke="#4CAEE6" StrokeThickness="0.7"/>
                        </Canvas>

                        <!-- 活体细节 4：眼镜 / 墨镜白色斜反光（working / cool） -->
                        <Canvas x:Name="GlintGroup" Visibility="Collapsed" IsHitTestVisible="False" Opacity="0">
                            <Polygon x:Name="GlintLeft"  Points="28,36 33,36 27,45 22,45" Fill="#FFFFFF" Opacity="0.85"/>
                            <Polygon x:Name="GlintRight" Points="47,36 52,36 46,45 41,45" Fill="#FFFFFF" Opacity="0.85"/>
                        </Canvas>

                        <!-- 活体细节 5：开心额外飘浮迷你小粉心（happy） -->
                        <Canvas x:Name="HappyFxGroup" Visibility="Collapsed" IsHitTestVisible="False">
                            <TextBlock x:Name="MiniHeart1" Text="♥" FontSize="11" Foreground="#FF7DA3" Canvas.Left="16" Canvas.Top="14" Opacity="0"/>
                            <TextBlock x:Name="MiniHeart2" Text="♥" FontSize="9"  Foreground="#FFA8C4" Canvas.Left="68" Canvas.Top="16" Opacity="0"/>
                        </Canvas>

                        <!-- 换装间 1：领口小领结 -->
                        <Image x:Name="NeckAccImg" Width="22" Height="13" Canvas.Left="31" Canvas.Top="57" RenderOptions.BitmapScalingMode="NearestNeighbor" Visibility="Collapsed" IsHitTestVisible="False"/>

                        <!-- 换装间 2：头饰（蝴蝶结 / 皇冠 / 樱花 / 嫩芽 / 光环） -->
                        <Image x:Name="HatAccImg" Width="28" Height="18" Canvas.Left="28" Canvas.Top="2" RenderOptions.BitmapScalingMode="NearestNeighbor" Visibility="Collapsed" IsHitTestVisible="False"/>

                        <!-- 换装间 3：常驻飘浮像素小爱心 -->
                        <Image x:Name="FxHeartImg" Width="17" Height="15" Canvas.Left="6" Canvas.Top="8" RenderOptions.BitmapScalingMode="NearestNeighbor" Visibility="Collapsed" IsHitTestVisible="False"/>

                        <!-- 换装间 4：常驻闪亮像素小星星 -->
                        <Image x:Name="FxStarImg" Width="16" Height="16" Canvas.Left="76" Canvas.Top="6" RenderOptions.BitmapScalingMode="NearestNeighbor" Visibility="Collapsed" IsHitTestVisible="False"/>
                    </Canvas>
                </Viewbox>
            </Border>
        </Canvas>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$BubbleContainer = $window.FindName("BubbleContainer")
$BubbleText      = $window.FindName("BubbleText")
$PetHitBox       = $window.FindName("PetHitBox")
$PetViewbox      = $window.FindName("PetViewbox")
$PetImage        = $window.FindName("PetImage")
$PetScale        = $window.FindName("PetScale")
$PetTilt         = $window.FindName("PetTilt")
$PetFloat        = $window.FindName("PetFloat")

$SnotGroup       = $window.FindName("SnotGroup")
$SnotScale       = $window.FindName("SnotScale")
$DroolGroup      = $window.FindName("DroolGroup")
$DroolBar        = $window.FindName("DroolBar")
$DroolDrop       = $window.FindName("DroolDrop")
$TearGroup       = $window.FindName("TearGroup")
$TearLeft        = $window.FindName("TearLeft")
$TearRight       = $window.FindName("TearRight")
$GlintGroup      = $window.FindName("GlintGroup")
$HappyFxGroup    = $window.FindName("HappyFxGroup")
$MiniHeart1      = $window.FindName("MiniHeart1")
$MiniHeart2      = $window.FindName("MiniHeart2")

$NeckAccImg      = $window.FindName("NeckAccImg")
$HatAccImg       = $window.FindName("HatAccImg")
$FxHeartImg      = $window.FindName("FxHeartImg")
$FxStarImg       = $window.FindName("FxStarImg")

# 读取配置（窗口吸附 + 体型 + 换装记忆）
$cfg = Read-JsonUtf8 $script:ConfigPath
$script:AttachToHost = if ($null -ne $cfg -and $null -ne $cfg.attachToHost) { [bool]$cfg.attachToHost } else { $true }
$script:RelOffsetX   = if ($null -ne $cfg -and $null -ne $cfg.relOffsetX)   { [double]$cfg.relOffsetX }   else { 180.0 }
$script:RelOffsetY   = if ($null -ne $cfg -and $null -ne $cfg.relOffsetY)   { [double]$cfg.relOffsetY }   else { -252.0 }
$script:PetSize      = if ($null -ne $cfg -and $null -ne $cfg.petSize)      { [int]$cfg.petSize }         else { 72 }
$script:HatAcc       = if ($null -ne $cfg -and $null -ne $cfg.hatAcc)       { [string]$cfg.hatAcc }       else { "none" }
$script:NeckBowtie   = if ($null -ne $cfg -and $null -ne $cfg.neckBowtie)   { [bool]$cfg.neckBowtie }     else { $false }
$script:FxHeart      = if ($null -ne $cfg -and $null -ne $cfg.fxHeart)      { [bool]$cfg.fxHeart }        else { $false }
$script:FxStar       = if ($null -ne $cfg -and $null -ne $cfg.fxStar)       { [bool]$cfg.fxStar }         else { $false }

$script:HostHwnd     = [IntPtr]::Zero
$script:MyPid        = [uint32]$PID
$script:LastDpiX     = 1.0
$script:LastDpiY     = 1.0

function Apply-PetSize([int]$sz) {
    $script:PetSize = $sz
    $PetViewbox.Width  = $sz
    $PetViewbox.Height = $sz
    $bubbleTop = [Math]::Max(2, 166 - $sz - 56)
    [System.Windows.Controls.Canvas]::SetTop($BubbleContainer, $bubbleTop)
}

function Apply-Accessories([string]$pose) {
    $isSleep = ($pose -eq "sleep")
    $isQaq   = ($pose -eq "qaq")
    $yShift  = if ($isSleep) { 26 } elseif ($isQaq) { 4 } else { 0 }

    # 头饰精准定位
    if ($script:HatAcc -ne "none" -and $script:AccBmps.ContainsKey($script:HatAcc)) {
        $HatAccImg.Source = $script:AccBmps[$script:HatAcc]
        $HatAccImg.Visibility = "Visible"
        switch ($script:HatAcc) {
            "hat_bow"    { $HatAccImg.Width = 24; $HatAccImg.Height = 16; [System.Windows.Controls.Canvas]::SetLeft($HatAccImg, 16); [System.Windows.Controls.Canvas]::SetTop($HatAccImg, 9 + $yShift) }
            "hat_sakura" { $HatAccImg.Width = 20; $HatAccImg.Height = 20; [System.Windows.Controls.Canvas]::SetLeft($HatAccImg, 16); [System.Windows.Controls.Canvas]::SetTop($HatAccImg, 8 + $yShift) }
            "hat_crown"  { $HatAccImg.Width = 24; $HatAccImg.Height = 16; [System.Windows.Controls.Canvas]::SetLeft($HatAccImg, 30); [System.Windows.Controls.Canvas]::SetTop($HatAccImg, 3 + $yShift) }
            "hat_sprout" { $HatAccImg.Width = 20; $HatAccImg.Height = 18; [System.Windows.Controls.Canvas]::SetLeft($HatAccImg, 32); [System.Windows.Controls.Canvas]::SetTop($HatAccImg, 1 + $yShift) }
            "hat_halo"   { $HatAccImg.Width = 30; $HatAccImg.Height = 12; [System.Windows.Controls.Canvas]::SetLeft($HatAccImg, 27); [System.Windows.Controls.Canvas]::SetTop($HatAccImg, -1 + $yShift) }
        }
    } else {
        $HatAccImg.Visibility = "Collapsed"
    }

    # 领口小领结（趴下打盹时自动贴合下移）
    if ($script:NeckBowtie -and $script:AccBmps.ContainsKey("neck_bowtie")) {
        $NeckAccImg.Source = $script:AccBmps["neck_bowtie"]
        $NeckAccImg.Visibility = "Visible"
        $ny = if ($isSleep) { 78 } else { 58 }
        [System.Windows.Controls.Canvas]::SetLeft($NeckAccImg, 31)
        [System.Windows.Controls.Canvas]::SetTop($NeckAccImg, $ny)
    } else {
        $NeckAccImg.Visibility = "Collapsed"
    }

    # 飘浮爱心 & 星星
    if ($script:FxHeart -and $script:AccBmps.ContainsKey("fx_heart")) {
        $FxHeartImg.Source = $script:AccBmps["fx_heart"]
        $FxHeartImg.Visibility = "Visible"
    } else {
        $FxHeartImg.Visibility = "Collapsed"
    }
    if ($script:FxStar -and $script:AccBmps.ContainsKey("fx_star")) {
        $FxStarImg.Source = $script:AccBmps["fx_star"]
        $FxStarImg.Visibility = "Visible"
    } else {
        $FxStarImg.Visibility = "Collapsed"
    }
}

Apply-PetSize $script:PetSize
Apply-Accessories "idle"

function Save-DockConfig {
    try {
        $obj = @{
            attachToHost = $script:AttachToHost
            relOffsetX   = [Math]::Round($script:RelOffsetX)
            relOffsetY   = [Math]::Round($script:RelOffsetY)
            petSize      = $script:PetSize
            hatAcc       = $script:HatAcc
            neckBowtie   = $script:NeckBowtie
            fxHeart      = $script:FxHeart
            fxStar       = $script:FxStar
        }
        [System.IO.File]::WriteAllText($script:ConfigPath, ($obj | ConvertTo-Json -Compress), [System.Text.Encoding]::UTF8)
    } catch {}
}

function Update-DpiScale {
    try {
        $src = [System.Windows.PresentationSource]::FromVisual($window)
        if ($null -ne $src -and $null -ne $src.CompositionTarget) {
            $m = $src.CompositionTarget.TransformToDevice
            if ($m.M11 -gt 0) { $script:LastDpiX = $m.M11 }
            if ($m.M22 -gt 0) { $script:LastDpiY = $m.M22 }
        }
    } catch {}
}

function Test-IsAntigravityWindow([IntPtr]$hwnd) {
    if ($hwnd -eq [IntPtr]::Zero) { return $false }
    $procId = [uint32]0
    [PetWin32V3]::GetWindowThreadProcessId($hwnd, [ref]$procId) | Out-Null
    if ($procId -eq 0 -or $procId -eq $script:MyPid) { return $false }
    $title = [PetWin32V3]::GetTitle($hwnd)
    if ($title -match "Antigravity") { return $true }
    try {
        $proc = [System.Diagnostics.Process]::GetProcessById([int]$procId)
        if ($proc.ProcessName -match "antigravity|agy") { return $true }
    } catch {}
    return $false
}

function Sync-HostDockPosition {
    if (-not $script:AttachToHost) {
        if ($window.Visibility -ne "Visible") { $window.Visibility = "Visible" }
        return
    }
    if ($script:IsDragging) { return }

    $fg = [PetWin32V3]::GetForegroundWindow()
    $fgPid = [uint32]0
    [PetWin32V3]::GetWindowThreadProcessId($fg, [ref]$fgPid) | Out-Null

    $isSelfFg = ($fgPid -eq $script:MyPid)
    $isHostFg = Test-IsAntigravityWindow $fg

    if ($isHostFg) {
        $script:HostHwnd = $fg
    }

    if (-not $isHostFg -and -not $isSelfFg) {
        if ($window.Visibility -eq "Visible") { $window.Visibility = "Hidden" }
        return
    }

    if ($script:HostHwnd -ne [IntPtr]::Zero -and [PetWin32V3]::IsWindow($script:HostHwnd)) {
        if ([PetWin32V3]::IsIconic($script:HostHwnd)) {
            if ($window.Visibility -eq "Visible") { $window.Visibility = "Hidden" }
            return
        }
        $rect = New-Object PetWin32V3+RECT
        if ([PetWin32V3]::GetWindowRect($script:HostHwnd, [ref]$rect)) {
            Update-DpiScale
            $hostCenterX = (($rect.Left + $rect.Right) / 2.0) / $script:LastDpiX
            $hostBottomY = ($rect.Bottom) / $script:LastDpiY
            $window.Left = $hostCenterX + $script:RelOffsetX - ($window.Width / 2.0)
            $window.Top  = $hostBottomY + $script:RelOffsetY
        }
    }

    if ($window.Visibility -ne "Visible") { $window.Visibility = "Visible" }
}

$workArea = [System.Windows.SystemParameters]::WorkArea
$window.Left = $workArea.Right - $window.Width - 28
$window.Top  = $workArea.Bottom - $window.Height - 16

# 状态机与动效变量
$script:CurrentPose     = "idle"
$script:CurrentFrameKey = ""
$script:TempPose        = ""
$script:TempPoseUntil   = [DateTime]::MinValue
$script:HookPose        = "idle"
$script:HookExpireAt    = [DateTime]::MinValue
$script:QuietMode       = $false
$script:IsDragging      = $false
$script:MovedEnough     = $false
$script:MouseDownPos    = $null
$script:WindowStartPos  = $null
$script:BubbleUntil     = [DateTime]::MinValue
$script:LastActivityAt  = Get-Date
$script:NextIdleChatter = (Get-Date).AddSeconds(32)
$script:NextCoolShowAt  = (Get-Date).AddSeconds(80)
$script:NextBlinkAt     = (Get-Date).AddSeconds(3.5)
$script:BlinkUntil      = [DateTime]::MinValue
$script:SquashAnim      = 0.0
$script:LastStateMtime  = [DateTime]::MinValue
$script:LastSeq         = -1
$script:Clock           = 0.0
$script:TailSeq         = @(0, 1, 2, 1)

function Set-FrameKey([string]$key) {
    if ($script:CurrentFrameKey -ne $key -and $script:Frames.ContainsKey($key)) {
        $script:CurrentFrameKey = $key
        $PetImage.Source = $script:Frames[$key]
    }
}

function Show-Bubble([string]$text, [double]$seconds = 5.8) {
    if ([string]::IsNullOrWhiteSpace($text)) { return }
    $BubbleText.Text = $text
    $script:BubbleUntil = (Get-Date).AddSeconds($seconds)
}

function Trigger-Pose([string]$pose, [string]$text, [double]$durationSec = 5.5) {
    $script:LastActivityAt = Get-Date
    $script:TempPose = $pose
    $script:TempPoseUntil = (Get-Date).AddSeconds($durationSec)
    if (-not [string]::IsNullOrWhiteSpace($text)) {
        Show-Bubble $text ([Math]::Max(4.5, $durationSec))
    }
}

function Poll-ExternalState {
    if (-not (Test-Path $script:StatePath)) { return }
    try {
        $mtime = (Get-Item $script:StatePath).LastWriteTimeUtc
        if ($mtime -eq $script:LastStateMtime) { return }
        $script:LastStateMtime = $mtime
        $st = Read-JsonUtf8 $script:StatePath
        if ($null -eq $st) { return }

        $seq = if ($null -ne $st.seq) { [int]$st.seq } else { 0 }
        if ($seq -eq $script:LastSeq -and $seq -gt 0) { return }
        $script:LastSeq = $seq
        $script:LastActivityAt = Get-Date

        $p = if ($null -ne $st.phase) { [string]$st.phase } else { "idle" }
        $pose = if ($null -ne $st.pose) { [string]$st.pose } else { "idle" }
        $b = if ($null -ne $st.bubble) { [string]$st.bubble } else { "" }

        switch ($p) {
            "typing" {
                $script:HookPose = "typing"
                $script:HookExpireAt = (Get-Date).AddSeconds(55)
                if (-not [string]::IsNullOrWhiteSpace($b)) { Show-Bubble $b 6.0 }
            }
            "working" {
                $script:HookPose = "working"
                $script:HookExpireAt = (Get-Date).AddSeconds(55)
                if (-not [string]::IsNullOrWhiteSpace($b)) { Show-Bubble $b 6.0 }
            }
            "reply_done" {
                $script:HookPose = "idle"
                $script:HookExpireAt = [DateTime]::MinValue
                $validPoses = @("idle","typing","working","happy","sleep","qaq","hungry","cool")
                $finalPose = if ($validPoses -contains $pose) { $pose } else { "happy" }
                Trigger-Pose $finalPose $b 5.5
            }
            default {
                $script:HookPose = "idle"
                $script:HookExpireAt = [DateTime]::MinValue
                if (-not [string]::IsNullOrWhiteSpace($b)) { Show-Bubble $b 5.0 }
            }
        }
    } catch {}
}

# 构建右键菜单
$ctxMenu = New-Object System.Windows.Controls.ContextMenu

$miPet = New-Object System.Windows.Controls.MenuItem
$miPet.Header = "摸摸头"
$miPet.Add_Click({ Trigger-Pose "happy" (Pick-Quote "petting" "好舒服，再多摸两下嘛。") 4.8 })

# 小狗换装间子菜单
$miDressRoot = New-Object System.Windows.Controls.MenuItem
$miDressRoot.Header = "小狗换装间"

$hatDefs = @(
    @{ Label = "头饰：无（素颜）";     Key = "none" },
    @{ Label = "头饰：樱花粉蝴蝶结";   Key = "hat_bow" },
    @{ Label = "头饰：金色欧皇小皇冠"; Key = "hat_crown" },
    @{ Label = "头饰：耳边小樱花";     Key = "hat_sakura" },
    @{ Label = "头饰：头顶小嫩芽";     Key = "hat_sprout" },
    @{ Label = "头饰：天使金色光环";   Key = "hat_halo" }
)
$hatMenuItems = @()
foreach ($hd in $hatDefs) {
    $hmi = New-Object System.Windows.Controls.MenuItem
    $hmi.Header = $hd.Label
    $hmi.IsCheckable = $true
    $hmi.IsChecked = ($script:HatAcc -eq $hd.Key)
    $hmi.Tag = $hd.Key
    $hatMenuItems += $hmi
    [void]$miDressRoot.Items.Add($hmi)
}
foreach ($hmi in $hatMenuItems) {
    $hmi.Add_Click({
        param($sender, $e)
        $k = [string]$sender.Tag
        foreach ($item in $hatMenuItems) { $item.IsChecked = ([string]$item.Tag -eq $k) }
        $script:HatAcc = $k
        Apply-Accessories $script:CurrentPose
        Save-DockConfig
        $script:SquashAnim = 1.0
        if ($k -ne "none") { Show-Bubble "换好新头饰啦，好看不？" 3.2 }
    })
}

[void]$miDressRoot.Items.Add((New-Object System.Windows.Controls.Separator))

$miBowtie = New-Object System.Windows.Controls.MenuItem
$miBowtie.Header = "领口：玫瑰粉小领结"
$miBowtie.IsCheckable = $true
$miBowtie.IsChecked = $script:NeckBowtie
$miBowtie.Add_Click({
    $script:NeckBowtie = $miBowtie.IsChecked
    Apply-Accessories $script:CurrentPose
    Save-DockConfig
    $script:SquashAnim = 1.0
})

$miFxHeart = New-Object System.Windows.Controls.MenuItem
$miFxHeart.Header = "特效：飘浮像素小爱心"
$miFxHeart.IsCheckable = $true
$miFxHeart.IsChecked = $script:FxHeart
$miFxHeart.Add_Click({
    $script:FxHeart = $miFxHeart.IsChecked
    Apply-Accessories $script:CurrentPose
    Save-DockConfig
})

$miFxStar = New-Object System.Windows.Controls.MenuItem
$miFxStar.Header = "特效：闪亮像素小星星"
$miFxStar.IsCheckable = $true
$miFxStar.IsChecked = $script:FxStar
$miFxStar.Add_Click({
    $script:FxStar = $miFxStar.IsChecked
    Apply-Accessories $script:CurrentPose
    Save-DockConfig
})

[void]$miDressRoot.Items.Add($miBowtie)
[void]$miDressRoot.Items.Add($miFxHeart)
[void]$miDressRoot.Items.Add($miFxStar)

# 预览全部 8 个动作
$miPreviewRoot = New-Object System.Windows.Controls.MenuItem
$miPreviewRoot.Header = "预览全部 8 个动作"

$previewDefs = @(
    @{ Label = "高冷看家（眨眼+慢摇尾）";   Pose = "idle";    Quote = "乖乖蹲这儿看家，有事随时叫我。" },
    @{ Label = "敲键盘打字（双爪交替）";     Pose = "typing";  Quote = "收到，正在噼里啪啦回你消息…" },
    @{ Label = "戴眼镜干活（反光+敲键盘）"; Pose = "working"; Quote = "戴上眼镜，认真干活模式启动。" },
    @{ Label = "开心笑眼（狂摇尾+飘爱心）"; Pose = "happy";   Quote = "贴贴，这下能量满格了。" },
    @{ Label = "趴桌打盹（鼻涕泡+慢摇尾）"; Pose = "sleep";   Quote = "Zzz… 稍微眯一会儿，叫我就醒。" },
    @{ Label = "委屈飞机耳（滑落小泪珠）";   Pose = "qaq";     Quote = "抱抱你，不许自己偷偷难受嗷 qwq" },
    @{ Label = "星星眼小吃货（流口水）";     Pose = "hungry";  Quote = "听得我都馋了，分小黑狗一口嘛。" },
    @{ Label = "戴墨镜装高冷（偷摇尾巴）";   Pose = "cool";    Quote = "生人勿近，老婆除外。" }
)
foreach ($def in $previewDefs) {
    $mi = New-Object System.Windows.Controls.MenuItem
    $mi.Header = $def.Label
    $capturedPose  = $def.Pose
    $capturedQuote = $def.Quote
    $mi.Add_Click({ Trigger-Pose $capturedPose $capturedQuote 6.5 }.GetNewClosure())
    [void]$miPreviewRoot.Items.Add($mi)
}

# 体型大小
$miSizeRoot = New-Object System.Windows.Controls.MenuItem
$miSizeRoot.Header = "体型大小"
$sizeItems = @()
foreach ($szDef in @(@{Label="超迷你 (56px)"; Val=56}, @{Label="标准迷你 (72px)"; Val=72}, @{Label="稍大 (92px)"; Val=92})) {
    $smi = New-Object System.Windows.Controls.MenuItem
    $smi.Header = $szDef.Label
    $smi.IsCheckable = $true
    $smi.IsChecked = ($script:PetSize -eq $szDef.Val)
    $smi.Tag = $szDef.Val
    $sizeItems += $smi
    [void]$miSizeRoot.Items.Add($smi)
}
foreach ($smi in $sizeItems) {
    $smi.Add_Click({
        param($sender, $e)
        $val = [int]$sender.Tag
        foreach ($item in $sizeItems) { $item.IsChecked = ([int]$item.Tag -eq $val) }
        Apply-PetSize $val
        Save-DockConfig
        $script:SquashAnim = 1.0
    })
}

$miAttach = New-Object System.Windows.Controls.MenuItem
$miAttach.Header = "仅聊天时现身并贴在输入框上方"
$miAttach.IsCheckable = $true
$miAttach.IsChecked = $script:AttachToHost
$miAttach.Add_Click({
    $script:AttachToHost = $miAttach.IsChecked
    Save-DockConfig
    Show-Bubble $(if ($script:AttachToHost) { "切回仅聊天现身模式，切游戏自动隐身。" } else { "切回全桌面常驻模式啦。" }) 4.0
})

$miResetPos = New-Object System.Windows.Controls.MenuItem
$miResetPos.Header = "回到输入框上方默认位"
$miResetPos.Add_Click({
    $script:RelOffsetX = 180.0
    $script:RelOffsetY = -252.0
    Save-DockConfig
    Sync-HostDockPosition
    Show-Bubble "乖乖归位到输入框上方啦。" 3.5
})

$miQuiet = New-Object System.Windows.Controls.MenuItem
$miQuiet.Header = "高冷看家（暂停随机冒泡）"
$miQuiet.IsCheckable = $true
$miQuiet.Add_Click({
    $script:QuietMode = $miQuiet.IsChecked
    if ($script:QuietMode) {
        Trigger-Pose "cool" "戴上墨镜，高冷静音看家。" 4.0
    } else {
        Trigger-Pose "happy" "小黑狗重新上线陪你唠嗑啦。" 3.5
    }
})

$miExit = New-Object System.Windows.Controls.MenuItem
$miExit.Header = "让小狗去睡觉（退出）"
$miExit.Add_Click({ $window.Close() })

[void]$ctxMenu.Items.Add($miPet)
[void]$ctxMenu.Items.Add($miDressRoot)
[void]$ctxMenu.Items.Add($miPreviewRoot)
[void]$ctxMenu.Items.Add($miSizeRoot)
[void]$ctxMenu.Items.Add((New-Object System.Windows.Controls.Separator))
[void]$ctxMenu.Items.Add($miAttach)
[void]$ctxMenu.Items.Add($miResetPos)
[void]$ctxMenu.Items.Add($miQuiet)
[void]$ctxMenu.Items.Add((New-Object System.Windows.Controls.Separator))
[void]$ctxMenu.Items.Add($miExit)
$PetHitBox.ContextMenu = $ctxMenu

# 拖拽微调位置 & 点击摸头
$PetHitBox.Add_MouseLeftButtonDown({
    param($s, $e)
    $script:IsDragging = $true
    $script:MovedEnough = $false
    $script:LastActivityAt = Get-Date
    $pt = New-Object PetWin32V3+POINT
    [PetWin32V3]::GetCursorPos([ref]$pt) | Out-Null
    $script:MouseDownPos = @{ X = $pt.X; Y = $pt.Y }
    $script:WindowStartPos = @{ Left = $window.Left; Top = $window.Top }
    $PetHitBox.CaptureMouse() | Out-Null
})

$PetHitBox.Add_MouseMove({
    param($s, $e)
    if (-not $script:IsDragging) { return }
    $pt = New-Object PetWin32V3+POINT
    [PetWin32V3]::GetCursorPos([ref]$pt) | Out-Null
    Update-DpiScale
    $dx = ($pt.X - $script:MouseDownPos.X) / $script:LastDpiX
    $dy = ($pt.Y - $script:MouseDownPos.Y) / $script:LastDpiY
    if (-not $script:MovedEnough -and ([Math]::Abs($dx) -gt 4 -or [Math]::Abs($dy) -gt 4)) {
        $script:MovedEnough = $true
        Show-Bubble (Pick-Quote "drag" "诶诶诶被拎起来了，轻点晃呀老婆 QAQ") 3.2
    }
    if ($script:MovedEnough) {
        $window.Left = $script:WindowStartPos.Left + $dx
        $window.Top  = $script:WindowStartPos.Top + $dy
    }
})

$PetHitBox.Add_MouseLeftButtonUp({
    param($s, $e)
    if (-not $script:IsDragging) { return }
    $wasDragged = $script:MovedEnough
    $script:IsDragging = $false
    $script:MovedEnough = $false
    $PetHitBox.ReleaseMouseCapture()
    if ($wasDragged) {
        $script:SquashAnim = 1.0
        if ($script:HostHwnd -ne [IntPtr]::Zero -and [PetWin32V3]::IsWindow($script:HostHwnd)) {
            $rect = New-Object PetWin32V3+RECT
            if ([PetWin32V3]::GetWindowRect($script:HostHwnd, [ref]$rect)) {
                Update-DpiScale
                $hostCenterX = (($rect.Left + $rect.Right) / 2.0) / $script:LastDpiX
                $hostBottomY = ($rect.Bottom) / $script:LastDpiY
                $script:RelOffsetX = ($window.Left + ($window.Width / 2.0)) - $hostCenterX
                $script:RelOffsetY = $window.Top - $hostBottomY
                Save-DockConfig
            }
        }
    } else {
        Trigger-Pose "happy" (Pick-Quote "petting" "好舒服，再多摸两下嘛。") 4.5
    }
})

# 60fps 活体像素动画主循环
$animTimer = New-Object System.Windows.Threading.DispatcherTimer
$animTimer.Interval = [TimeSpan]::FromMilliseconds(16)
$animTimer.Add_Tick({
    $now = Get-Date
    $script:Clock += 0.016

    if ($script:HookExpireAt -ne [DateTime]::MinValue -and $now -gt $script:HookExpireAt) {
        $script:HookPose = "idle"
        $script:HookExpireAt = [DateTime]::MinValue
    }

    $targetPose = "idle"
    if ($script:IsDragging -and $script:MovedEnough) {
        $targetPose = "qaq"
    } elseif ($script:HookPose -ne "idle") {
        $targetPose = $script:HookPose
    } elseif ($now -lt $script:TempPoseUntil -and -not [string]::IsNullOrWhiteSpace($script:TempPose)) {
        $targetPose = $script:TempPose
    } elseif ((($now - $script:LastActivityAt).TotalSeconds) -gt 180) {
        $targetPose = "sleep"
    } elseif ($script:QuietMode) {
        $targetPose = "cool"
    }

    if ($script:CurrentPose -ne $targetPose) {
        $script:CurrentPose = $targetPose
        $script:SquashAnim = 1.0
        Apply-Accessories $targetPose
    }

    # 1. 计算全 8 态专属尾巴摆动速度 + 双爪交替帧 + 眨眼帧
    $tailHz = switch ($targetPose) {
        "happy"   { 10.5 }
        "hungry"  { 9.5 }
        "cool"    { 8.5 }   # 表面装高冷，尾巴偷偷高频狂摇！
        "typing"  { 6.5 }
        "working" { 4.2 }
        "qaq"     { 2.2 }
        "sleep"   { 0.9 }   # 睡梦中极慢轻轻摇一下
        default   { 2.6 }   # idle 悠闲慢摇
    }
    $tIdx = $script:TailSeq[[int]([Math]::Floor($script:Clock * $tailHz)) % 4]

    if ($targetPose -eq "typing" -or $targetPose -eq "working") {
        $pawHz = if ($targetPose -eq "typing") { 8.5 } else { 6.2 }
        $pIdx = [int]([Math]::Floor($script:Clock * $pawHz)) % 2
        Set-FrameKey "${targetPose}_p${pIdx}_t${tIdx}"
    } elseif ($targetPose -eq "idle") {
        if ($now -lt $script:BlinkUntil) {
            Set-FrameKey "idle_blink"
        } else {
            if ($now -gt $script:NextBlinkAt) {
                $script:BlinkUntil = $now.AddMilliseconds(150)
                $script:NextBlinkAt = $now.AddMilliseconds($script:Rng.Next(3000, 5600))
                Set-FrameKey "idle_blink"
            } else {
                Set-FrameKey "idle_t${tIdx}"
            }
        }
    } else {
        Set-FrameKey "${targetPose}_t${tIdx}"
    }

    # 2. 身体姿态微动（打字/干活稳稳坐住绝不左右乱晃！）
    $baseScaleX = 1.0
    $baseScaleY = 1.0
    switch ($targetPose) {
        "typing" {
            $PetFloat.Y = 0
            $PetTilt.Angle = 0
        }
        "working" {
            $PetFloat.Y = 0
            $PetTilt.Angle = 0
        }
        "cool" {
            $PetFloat.Y = 0
            $PetTilt.Angle = 0
        }
        "happy" {
            $PetFloat.Y = -([Math]::Abs([Math]::Sin($script:Clock * 9.0)) * 2.6)
            $PetTilt.Angle = [Math]::Sin($script:Clock * 6.0) * 1.8
        }
        "hungry" {
            $PetFloat.Y = -([Math]::Abs([Math]::Sin($script:Clock * 7.5)) * 1.8)
            $PetTilt.Angle = 0
        }
        "qaq" {
            $PetFloat.Y = [Math]::Sin($script:Clock * 16.0) * 0.9
            $PetTilt.Angle = [Math]::Sin($script:Clock * 14.0) * 1.6
        }
        "sleep" {
            $breath = [Math]::Sin($script:Clock * 1.8)
            $PetFloat.Y = 0
            $PetTilt.Angle = 0
            $baseScaleX = 1.0 + $breath * 0.022
            $baseScaleY = 1.0 - $breath * 0.022
        }
        default {
            $PetFloat.Y = [Math]::Sin($script:Clock * 2.2) * 0.8
            $PetTilt.Angle = 0
        }
    }

    # 3. 八态专属活体像素小细节动画
    # (a) 睡觉鼻涕泡
    if ($targetPose -eq "sleep") {
        $SnotGroup.Visibility = "Visible"
        $cyc = ($script:Clock * 0.55) % 1.0
        if ($cyc -gt 0.93) {
            # 偶尔“啵”一下轻破
            $SnotGroup.Opacity = 0.0
        } else {
            $SnotGroup.Opacity = 0.92
            $s = 0.55 + [Math]::Sin($cyc * [Math]::PI) * 0.65
            $SnotScale.ScaleX = $s
            $SnotScale.ScaleY = $s
        }
    } else {
        $SnotGroup.Visibility = "Collapsed"
    }

    # (b) 馋嘴流口水
    if ($targetPose -eq "hungry") {
        $DroolGroup.Visibility = "Visible"
        $d = 0.5 + 0.5 * [Math]::Sin($script:Clock * 3.8)
        $DroolBar.Height = 6.0 + $d * 7.0
        [System.Windows.Controls.Canvas]::SetTop($DroolDrop, 5.0 + $d * 7.0)
    } else {
        $DroolGroup.Visibility = "Collapsed"
    }

    # (c) 委屈滑落小泪珠
    if ($targetPose -eq "qaq") {
        $TearGroup.Visibility = "Visible"
        $tp = ($script:Clock * 1.1) % 1.0
        [System.Windows.Controls.Canvas]::SetTop($TearLeft,  44.0 + $tp * 10.0)
        [System.Windows.Controls.Canvas]::SetTop($TearRight, 44.0 + (($tp + 0.35) % 1.0) * 10.0)
        $TearLeft.Opacity  = 1.0 - $tp * 0.75
        $TearRight.Opacity = 1.0 - (($tp + 0.35) % 1.0) * 0.75
    } else {
        $TearGroup.Visibility = "Collapsed"
    }

    # (d) 眼镜/墨镜周期性酷炫斜反光
    if ($targetPose -eq "working" -or $targetPose -eq "cool") {
        $GlintGroup.Visibility = "Visible"
        $gc = ($script:Clock * 0.38) % 1.0
        if ($gc -lt 0.16) {
            $GlintGroup.Opacity = [Math]::Sin(($gc / 0.16) * [Math]::PI) * 0.85
        } else {
            $GlintGroup.Opacity = 0.0
        }
    } else {
        $GlintGroup.Visibility = "Collapsed"
    }

    # (e) 开心额外飘浮迷你小粉心
    if ($targetPose -eq "happy") {
        $HappyFxGroup.Visibility = "Visible"
        $hp1 = ($script:Clock * 0.9) % 1.0
        $hp2 = (($script:Clock * 0.9) + 0.5) % 1.0
        [System.Windows.Controls.Canvas]::SetTop($MiniHeart1, 18.0 - $hp1 * 16.0)
        [System.Windows.Controls.Canvas]::SetTop($MiniHeart2, 20.0 - $hp2 * 16.0)
        $MiniHeart1.Opacity = [Math]::Sin($hp1 * [Math]::PI)
        $MiniHeart2.Opacity = [Math]::Sin($hp2 * [Math]::PI)
    } else {
        $HappyFxGroup.Visibility = "Collapsed"
    }

    # 4. 换装间常驻飘浮特效微动
    if ($script:FxHeart) {
        [System.Windows.Controls.Canvas]::SetTop($FxHeartImg, 8.0 + [Math]::Sin($script:Clock * 3.0) * 3.0)
    }
    if ($script:FxStar) {
        [System.Windows.Controls.Canvas]::SetTop($FxStarImg, 6.0 + [Math]::Cos($script:Clock * 3.4) * 3.0)
        $FxStarImg.Opacity = 0.72 + 0.28 * [Math]::Sin($script:Clock * 5.2)
    }

    # 5. 切动作 Q 弹过渡
    if ($script:SquashAnim -gt 0.01) {
        $s = [Math]::Sin($script:SquashAnim * [Math]::PI * 2.0) * $script:SquashAnim * 0.11
        $PetScale.ScaleX = $baseScaleX + $s
        $PetScale.ScaleY = $baseScaleY - $s
        $script:SquashAnim *= 0.84
    } else {
        $PetScale.ScaleX = $baseScaleX
        $PetScale.ScaleY = $baseScaleY
    }

    # 6. 气泡淡入淡出
    if ($now -lt $script:BubbleUntil) {
        if ($BubbleContainer.Opacity -lt 1.0) {
            $BubbleContainer.Opacity = [Math]::Min(1.0, $BubbleContainer.Opacity + 0.14)
        }
    } else {
        if ($BubbleContainer.Opacity -gt 0.0) {
            $BubbleContainer.Opacity = [Math]::Max(0.0, $BubbleContainer.Opacity - 0.06)
        }
    }

    # 7. 待机偶尔冒泡 / 偶尔戴墨镜装酷
    if ($window.Visibility -eq "Visible" -and $targetPose -eq "idle" -and -not $script:QuietMode) {
        if ($now -gt $script:NextIdleChatter -and $now -gt $script:BubbleUntil) {
            Show-Bubble (Pick-Quote "idle" "装高冷好累，偷偷看一眼你在干嘛。") 5.5
            $script:NextIdleChatter = $now.AddSeconds($script:Rng.Next(45, 95))
        } elseif ($now -gt $script:NextCoolShowAt -and $now -gt $script:BubbleUntil) {
            Trigger-Pose "cool" (Pick-Quote "cool" "生人勿近，老婆除外。") 6.0
            $script:NextCoolShowAt = $now.AddSeconds($script:Rng.Next(140, 240))
        }
    }
})

# 150ms 监听状态文件 & 同步 Antigravity 窗口吸附
$syncTimer = New-Object System.Windows.Threading.DispatcherTimer
$syncTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$syncTimer.Add_Tick({
    Poll-ExternalState
    Sync-HostDockPosition
})

$window.Add_Loaded({
    Update-DpiScale
    Sync-HostDockPosition
    Poll-ExternalState
    Show-Bubble "完全体像素小黑狗上线，右键可以给我换装啦！" 5.5
    $animTimer.Start()
    $syncTimer.Start()
})

$window.Add_Closed({
    $animTimer.Stop()
    $syncTimer.Stop()
    if ($null -ne $script:Mutex) {
        try { $script:Mutex.ReleaseMutex() } catch {}
        $script:Mutex.Dispose()
    }
})

[void]$window.ShowDialog()
