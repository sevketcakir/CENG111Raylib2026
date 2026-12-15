<#
.SYNOPSIS
    Windows için çoklu kurulum destekli raylib C derleme ve ortam tespit betiği.

.DESCRIPTION
    Dev-C++ (MinGW64 / TDM-GCC), resmi raylib kurulumu (C:\raylib\w64devkit),
    bağımsız w64devkit, MSYS2 (UCRT64 / MinGW64) ve PATH üzerindeki gcc kurulumlarını
    otomatik olarak algılar. PATH ayarı yapmamış öğrencilerde bile çalışır.
#>

[CmdletBinding()]
param(
    [string[]]$Source = @(),
    [string]$AllDir = "",
    [string]$Output = "",
    [ValidateSet("debug", "release", "Debug", "Release")]
    [string]$Mode = "debug",
    [switch]$Web,
    [switch]$Run,
    [switch]$Check,
    [switch]$GenerateCompileCommands,
    [switch]$NoCompileCommands
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path
$NormalizedMode = $Mode.ToLowerInvariant()
if ($GenerateCompileCommands) { $Check = $true }

# Yerel ortam ayar dosyasını (raylib.local.env) oku
$LocalEnv = @{}
$EnvFilePath = if ($env:RAYLIB_LOCAL_ENV_FILE) { $env:RAYLIB_LOCAL_ENV_FILE } else { Join-Path $RepoRoot "raylib.local.env" }
if (Test-Path $EnvFilePath) {
    foreach ($rawLine in Get-Content -Path $EnvFilePath -Encoding UTF8) {
        $line = $rawLine.Trim()
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith("#")) { continue }
        if ($line -match '^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') {
            $k = $matches[1]
            $v = $matches[2].Trim()
            if (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'"))) {
                $v = $v.Substring(1, $v.Length - 2)
            }
            $LocalEnv[$k] = $v
        }
    }
}

function Get-ConfigVar {
    param([string]$Name)
    $envVal = [Environment]::GetEnvironmentVariable($Name)
    if (-not [string]::IsNullOrWhiteSpace($envVal)) { return $envVal }
    if ($LocalEnv.ContainsKey($Name) -and -not [string]::IsNullOrWhiteSpace($LocalEnv[$Name])) {
        return $LocalEnv[$Name]
    }
    return $null
}

# Arama günlüğü
$SearchedCompilers = New-Object System.Collections.Generic.List[string]
$SearchedRaylib = New-Object System.Collections.Generic.List[string]

$KnownCompilerBins = @(
    "C:\raylib\w64devkit\bin",
    "C:\raylib\mingw\bin",
    "D:\raylib\w64devkit\bin",
    "D:\raylib\mingw\bin",
    "C:\w64devkit\bin",
    "D:\w64devkit\bin",
    "C:\tools\w64devkit\bin",
    (Join-Path $env:USERPROFILE "w64devkit\bin"),
    "C:\msys64\ucrt64\bin",
    "C:\msys64\mingw64\bin",
    "C:\msys64\mingw32\bin",
    "C:\Program Files (x86)\Dev-Cpp\MinGW64\bin",
    "C:\Program Files (x86)\Dev-Cpp\TDM-GCC-64\bin",
    "C:\Program Files\Dev-Cpp\MinGW64\bin",
    "C:\Program Files\Dev-Cpp\TDM-GCC-64\bin",
    "C:\Dev-Cpp\MinGW64\bin",
    "C:\Dev-Cpp\TDM-GCC-64\bin",
    "C:\Dev-Cpp\bin",
    "D:\Dev-Cpp\MinGW64\bin",
    "C:\TDM-GCC-64\bin",
    "C:\mingw64\bin",
    "C:\MinGW\bin"
)

function Find-GccCompiler {
    # 1) COMPILER_PATH (raylib.local.env veya ortam değişkeni)
    $customBin = Get-ConfigVar "COMPILER_PATH"
    if ($customBin) {
        $cand = if ($customBin.EndsWith("gcc.exe", [System.StringComparison]::OrdinalIgnoreCase)) { $customBin } else { Join-Path $customBin "gcc.exe" }
        $SearchedCompilers.Add("$cand (COMPILER_PATH)")
        if (Test-Path $cand) { return (Resolve-Path $cand).Path }
    }

    # 2) PATH üzerindeki gcc.exe
    $SearchedCompilers.Add("PATH (gcc.exe)")
    $cmd = Get-Command "gcc.exe" -ErrorAction SilentlyContinue
    if ($cmd -and (Test-Path $cmd.Source)) {
        return $cmd.Source
    }

    # 3) Yaygın Windows öğrenci kurulum klasörleri (raylib kurulumu, w64devkit, MSYS2, Dev-C++, MinGW)
    foreach ($binDir in $KnownCompilerBins) {
        if ([string]::IsNullOrWhiteSpace($binDir)) { continue }
        $gccPath = Join-Path $binDir "gcc.exe"
        $SearchedCompilers.Add($gccPath)
        if (Test-Path $gccPath) {
            return (Resolve-Path $gccPath).Path
        }
    }

    Write-Error (@(
        "[HATA] C derleyicisi (gcc.exe) bulunamadı!"
        "Kontrol edilen konumlar:"
        ($SearchedCompilers | ForEach-Object { "  - $_" })
        ""
        "Çözüm: raylib (w64devkit), Dev-C++ (MinGW64) veya MSYS2 kurun;"
        "farklı bir klasöre kurduysanız 'raylib.local.env.example' dosyasını 'raylib.local.env'"
        "olarak kopyalayıp COMPILER_PATH=... satırını ayarlayın."
    ) -join [Environment]::NewLine)
}

function Test-RaylibLibDir {
    param([string]$LibDir)
    if (-not (Test-Path $LibDir)) { return $false }
    return (Test-Path (Join-Path $LibDir "libraylib.a")) -or (Test-Path (Join-Path $LibDir "libraylib.dll.a"))
}

function Find-RaylibInRoot {
    param(
        [string]$Root,
        [string]$Label
    )
    if ([string]::IsNullOrWhiteSpace($Root) -or -not (Test-Path $Root)) { return $null }

    $result = @{
        IncludeDir = $null
        LibDir     = $null
        RcData     = $null
        SourceDesc = $null
    }

    # Düzen A: <root>\include\raylib.h + <root>\lib\libraylib.*
    $incA = Join-Path $Root "include"
    $libA = Join-Path $Root "lib"
    if ((Test-Path (Join-Path $incA "raylib.h")) -and (Test-RaylibLibDir $libA)) {
        $result.IncludeDir = (Resolve-Path $incA).Path
        $result.LibDir = (Resolve-Path $libA).Path
        $rcCand = Join-Path $Root "src\raylib.rc.data"
        if (Test-Path $rcCand) { $result.RcData = (Resolve-Path $rcCand).Path }
        $result.SourceDesc = "$Label ($Root)"
        return $result
    }

    # Düzen B: <root>\src\raylib.h + <root>\src\libraylib.a (resmi raylib Windows kurulumu)
    $srcDir = Join-Path $Root "src"
    if ((Test-Path (Join-Path $srcDir "raylib.h")) -and (Test-RaylibLibDir $srcDir)) {
        $result.IncludeDir = (Resolve-Path $srcDir).Path
        $result.LibDir = (Resolve-Path $srcDir).Path
        $rcCand = Join-Path $srcDir "raylib.rc.data"
        if (Test-Path $rcCand) { $result.RcData = (Resolve-Path $rcCand).Path }
        $result.SourceDesc = "$Label ($srcDir)"
        return $result
    }

    # Düzen C: Doğrudan src klasörü verildiyse
    if ((Test-Path (Join-Path $Root "raylib.h")) -and (Test-RaylibLibDir $Root)) {
        $result.IncludeDir = (Resolve-Path $Root).Path
        $result.LibDir = (Resolve-Path $Root).Path
        $rcCand = Join-Path $Root "raylib.rc.data"
        if (Test-Path $rcCand) { $result.RcData = (Resolve-Path $rcCand).Path }
        $result.SourceDesc = "$Label ($Root)"
        return $result
    }

    return $null
}

function Find-RaylibForCompilerBin {
    param(
        [string]$CompilerBinDir,
        [string]$LabelPrefix = "Eşleşen Toolchain"
    )
    if ([string]::IsNullOrWhiteSpace($CompilerBinDir) -or -not (Test-Path $CompilerBinDir)) { return $null }

    $compilerParent = Split-Path -Parent $CompilerBinDir
    if ([string]::IsNullOrWhiteSpace($compilerParent)) { return $null }

    $localRoots = New-Object System.Collections.Generic.List[object]
    $localRoots.Add(@{ Path = $compilerParent; Label = "$LabelPrefix Sysroot" })
    $localRoots.Add(@{ Path = (Join-Path $compilerParent "x86_64-w64-mingw32"); Label = "$LabelPrefix MinGW32 Sysroot" })

    # Resmi raylib paketi düzeni: <kök>\w64devkit\bin\gcc.exe <-> <kök>\raylib\src\libraylib.a
    $grandParent = Split-Path -Parent $compilerParent
    $parentLeaf = Split-Path -Leaf $compilerParent
    if (-not [string]::IsNullOrWhiteSpace($grandParent) -and ($parentLeaf -match '^(w64devkit|mingw|mingw64|mingw32)$')) {
        $localRoots.Add(@{ Path = (Join-Path $grandParent "raylib"); Label = "Resmi raylib paketi" })
        $localRoots.Add(@{ Path = $grandParent; Label = "Resmi raylib kökü" })
    }

    foreach ($entry in $localRoots) {
        $found = Find-RaylibInRoot -Root $entry.Path -Label $entry.Label
        if ($found) { return $found }
    }
    return $null
}

function Find-CompanionCompilerForRaylib {
    param([string]$RaylibDir)
    if ([string]::IsNullOrWhiteSpace($RaylibDir)) { return $null }

    $probeRoots = New-Object System.Collections.Generic.List[string]
    $cur = $RaylibDir
    for ($i = 0; $i -lt 3; $i++) {
        if ([string]::IsNullOrWhiteSpace($cur)) { break }
        $probeRoots.Add($cur)
        $parent = Split-Path -Parent $cur
        if ($parent -eq $cur) { break }
        $cur = $parent
    }

    foreach ($r in $probeRoots) {
        foreach ($sub in @("w64devkit\bin", "mingw\bin", "bin")) {
            $gccCand = Join-Path $r (Join-Path $sub "gcc.exe")
            if (Test-Path $gccCand) {
                return (Resolve-Path $gccCand).Path
            }
        }
    }
    return $null
}

function Find-RaylibInstallation {
    param([string]$CompilerBinDir)

    # 1) Açıkça belirtilen RAYLIB_INCLUDE + RAYLIB_LIB
    $incOverride = Get-ConfigVar "RAYLIB_INCLUDE"
    $libOverride = Get-ConfigVar "RAYLIB_LIB"
    if ($incOverride -and $libOverride) {
        $SearchedRaylib.Add("RAYLIB_INCLUDE=$incOverride | RAYLIB_LIB=$libOverride")
        if ((Test-Path (Join-Path $incOverride "raylib.h")) -and (Test-RaylibLibDir $libOverride)) {
            return @{
                IncludeDir = (Resolve-Path $incOverride).Path
                LibDir     = (Resolve-Path $libOverride).Path
                RcData     = $null
                SourceDesc = "RAYLIB_INCLUDE + RAYLIB_LIB"
            }
        }
    }

    # Aranacak kök klasör listesi
    $roots = New-Object System.Collections.Generic.List[object]

    $customRaylib = Get-ConfigVar "RAYLIB_PATH"
    if ($customRaylib) {
        $roots.Add(@{ Path = $customRaylib; Label = "RAYLIB_PATH" })
    }

    # 2) Algılanan derleyicinin kendi sysroot klasörü (Dev-C++ veya MSYS2 kurulumları için kritik)
    if (-not [string]::IsNullOrWhiteSpace($CompilerBinDir)) {
        $compilerParent = Split-Path -Parent $CompilerBinDir
        $roots.Add(@{ Path = $compilerParent; Label = "Derleyici Sysroot" })
        $roots.Add(@{ Path = (Join-Path $compilerParent "x86_64-w64-mingw32"); Label = "Derleyici MinGW32 Sysroot" })
    }

    # 3) Standart Windows raylib kurulum klasörleri
    $roots.Add(@{ Path = "C:\raylib\raylib"; Label = "Resmi raylib kurulumu (C:\raylib\raylib)" })
    $roots.Add(@{ Path = "C:\raylib"; Label = "C:\raylib" })
    $roots.Add(@{ Path = "D:\raylib\raylib"; Label = "D:\raylib\raylib" })
    $roots.Add(@{ Path = "D:\raylib"; Label = "D:\raylib" })
    $roots.Add(@{ Path = (Join-Path $env:USERPROFILE "raylib"); Label = "Kullanıcı klasörü raylib" })
    $roots.Add(@{ Path = (Join-Path $RepoRoot "raylib"); Label = "Repo içi raylib" })
    $roots.Add(@{ Path = "C:\msys64\ucrt64"; Label = "MSYS2 UCRT64" })
    $roots.Add(@{ Path = "C:\msys64\mingw64"; Label = "MSYS2 MinGW64" })
    $roots.Add(@{ Path = "C:\msys64\mingw32"; Label = "MSYS2 MinGW32" })
    $roots.Add(@{ Path = "C:\Program Files (x86)\Dev-Cpp\MinGW64"; Label = "Dev-C++ MinGW64" })
    $roots.Add(@{ Path = "C:\Program Files (x86)\Dev-Cpp\MinGW64\x86_64-w64-mingw32"; Label = "Dev-C++ MinGW32 Sysroot" })
    $roots.Add(@{ Path = "C:\Dev-Cpp\MinGW64"; Label = "C:\Dev-Cpp MinGW64" })

    foreach ($entry in $roots) {
        $root = $entry.Path
        $label = $entry.Label
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        $SearchedRaylib.Add("$root ($label)")
        $found = Find-RaylibInRoot -Root $root -Label $label
        if ($found) { return $found }
    }

    Write-Error (@(
        "[HATA] raylib başlık ve kütüphane dosyaları (raylib.h + libraylib.a) bulunamadı!"
        "Kontrol edilen konumlar:"
        ($SearchedRaylib | ForEach-Object { "  - $_" })
        ""
        "Çözüm: raylib'i C:\raylib altına veya Dev-C++/MSYS2 include+lib klasörlerine kurun;"
        "farklı bir klasör kullanıyorsanız 'raylib.local.env' içinde RAYLIB_PATH=... tanımlayın."
    ) -join [Environment]::NewLine)
}

function Resolve-DesktopToolchain {
    $customCompiler = Get-ConfigVar "COMPILER_PATH"
    $customRaylibPath = Get-ConfigVar "RAYLIB_PATH"
    $customRaylibInc = Get-ConfigVar "RAYLIB_INCLUDE"
    $customRaylibLib = Get-ConfigVar "RAYLIB_LIB"

    # 1) COMPILER_PATH açıkça verildiyse ona kesin öncelik ver
    if ($customCompiler) {
        $gcc = Find-GccCompiler
        $bin = Split-Path -Parent $gcc
        $rl = Find-RaylibInstallation -CompilerBinDir $bin
        return @{ GccExe = $gcc; RaylibInfo = $rl }
    }

    # 2) Yalnızca RAYLIB_* açıkça verildiyse önce raylib'i bul, eşleşen derleyiciyi ara
    if ($customRaylibPath -or ($customRaylibInc -and $customRaylibLib)) {
        $rl = Find-RaylibInstallation -CompilerBinDir ""
        $companion = Find-CompanionCompilerForRaylib -RaylibDir $rl.LibDir
        if (-not $companion -and $customRaylibPath) {
            $companion = Find-CompanionCompilerForRaylib -RaylibDir $customRaylibPath
        }
        $gcc = if ($companion) { $companion } else { Find-GccCompiler }
        return @{ GccExe = $gcc; RaylibInfo = $rl }
    }

    # 3) Otomatik eşleştirme: Önce aynı toolchain/pakete ait (derleyici + raylib) çiftlerini ara.
    #    Böylece PATH'teki eski Dev-C++/MinGW gcc.exe, C:\raylib\w64devkit ile derlenmiş libraylib.a ile karışmaz.
    $seenBins = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

    # 3a) PATH üzerindeki tüm gcc.exe adaylarından kendi raylib kurulumuna sahip olanı tercih et
    $pathCmds = @(Get-Command "gcc.exe" -All -ErrorAction SilentlyContinue)
    foreach ($cmd in $pathCmds) {
        if (-not $cmd -or -not (Test-Path $cmd.Source)) { continue }
        $gccPath = (Resolve-Path $cmd.Source).Path
        $binDir = Split-Path -Parent $gccPath
        if (-not $seenBins.Add($binDir)) { continue }
        $matchedRl = Find-RaylibForCompilerBin -CompilerBinDir $binDir -LabelPrefix "PATH Toolchain"
        if ($matchedRl) {
            return @{ GccExe = $gccPath; RaylibInfo = $matchedRl }
        }
    }

    # 3b) Bilinen kurulum klasörlerinden kendi raylib kütüphanesiyle eşleşen ilk çifti seç
    foreach ($binDir in $KnownCompilerBins) {
        if ([string]::IsNullOrWhiteSpace($binDir)) { continue }
        $gccCand = Join-Path $binDir "gcc.exe"
        if (-not (Test-Path $gccCand)) { continue }
        $gccPath = (Resolve-Path $gccCand).Path
        $resolvedBin = Split-Path -Parent $gccPath
        if (-not $seenBins.Add($resolvedBin)) { continue }
        $matchedRl = Find-RaylibForCompilerBin -CompilerBinDir $resolvedBin -LabelPrefix "Otomatik Toolchain"
        if ($matchedRl) {
            return @{ GccExe = $gccPath; RaylibInfo = $matchedRl }
        }
    }

    # 4) Eşleşen tek paket yoksa ayrı derleyici + raylib aramasına geri dön
    $gcc = Find-GccCompiler
    $bin = Split-Path -Parent $gcc
    $rl = Find-RaylibInstallation -CompilerBinDir $bin
    return @{ GccExe = $gcc; RaylibInfo = $rl }
}

function Test-ToolchainLinkCompatibility {
    param(
        [string]$CompilerExe,
        [hashtable]$RaylibInfo
    )
    $tmpDir = [System.IO.Path]::GetTempPath()
    $probeSrc = Join-Path $tmpDir "raylib_env_check_$PID.c"
    $probeExe = Join-Path $tmpDir "raylib_env_check_$PID.exe"
    $prevEap = $ErrorActionPreference
    try {
        Set-Content -Path $probeSrc -Value "#include <raylib.h>`nint main(void){ InitWindow(1, 1, `"`"); CloseWindow(); return 0; }`n" -Encoding ASCII
        $probeArgs = New-Object System.Collections.Generic.List[string]
        $probeArgs.Add($probeSrc)
        $probeArgs.Add("-o")
        $probeArgs.Add($probeExe)
        $probeArgs.Add("-std=c99")
        $probeArgs.Add("-DPLATFORM_DESKTOP")
        if ($RaylibInfo.RcData) { $probeArgs.Add($RaylibInfo.RcData) }
        $probeArgs.Add("-I$($RaylibInfo.IncludeDir)")
        $probeArgs.Add("-L$($RaylibInfo.LibDir)")
        $probeArgs.Add("-lraylib")
        $probeArgs.Add("-lopengl32")
        $probeArgs.Add("-lgdi32")
        $probeArgs.Add("-lwinmm")

        $ErrorActionPreference = "Continue"
        $output = & $CompilerExe @probeArgs 2>&1
        $exitCode = $LASTEXITCODE
        return @{
            Success = ($exitCode -eq 0)
            Output  = ($output | Out-String).Trim()
        }
    }
    finally {
        $ErrorActionPreference = $prevEap
        Remove-Item -Path $probeSrc, $probeExe -Force -ErrorAction SilentlyContinue
    }
}

function Ensure-DebuggerJunction {
    param([string]$CompilerBinDir)
    # launch.json'ın PATH olmadan gdb.exe bulabilmesi için gitignored NTFS junction oluştur
    $envRoot = Join-Path $RepoRoot ".raylib-env"
    $junctionPath = Join-Path $envRoot "bin"
    try {
        if (-not (Test-Path $envRoot)) {
            New-Item -ItemType Directory -Path $envRoot -Force | Out-Null
        }
        if (Test-Path $junctionPath) {
            $item = Get-Item $junctionPath -Force
            if ($item.LinkType -eq "Junction" -and $item.Target -eq $CompilerBinDir) {
                return $junctionPath
            }
            cmd /c rmdir "`"$junctionPath`"" 2>$null | Out-Null
            if (Test-Path $junctionPath) {
                Remove-Item $junctionPath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        New-Item -ItemType Junction -Path $junctionPath -Target $CompilerBinDir | Out-Null
        return $junctionPath
    }
    catch {
        Write-Warning "[UYARI] .raylib-env\bin bağlantısı oluşturulamadı (FAT32/exFAT disk veya yetki kısıtı). F5 hata ayıklama için gcc klasörünü PATH'e ekleyebilirsiniz: $CompilerBinDir"
        return $null
    }
}

function Update-CompileCommands {
    param(
        [string]$CompilerExe,
        [string]$IncludeDir
    )
    if ($NoCompileCommands) { return }
    $ccOut = Join-Path $RepoRoot "compile_commands.json"

    $cFiles = Get-ChildItem -Path $RepoRoot -Filter "*.c" -Recurse -File | Where-Object {
        $rel = $_.FullName.Substring($RepoRoot.Length).TrimStart('\', '/')
        -not ($rel -match '^(exclude|build|\.git|\.raylib-env)[\\/]' -or $rel -match '[\\/]build[\\/]')
    } | Sort-Object FullName

    $entries = @()
    foreach ($f in $cFiles) {
        $srcDir = Split-Path -Parent $f.FullName
        $entries += [ordered]@{
            directory = $RepoRoot
            arguments = @(
                $CompilerExe,
                "-Wall",
                "-std=c99",
                "-DPLATFORM_DESKTOP",
                "-I$IncludeDir",
                "-I$srcDir",
                "-c",
                $f.FullName
            )
            file = $f.FullName
        }
    }

    $json = ConvertTo-Json -InputObject @($entries) -Depth 4
    Set-Content -Path $ccOut -Value $json -Encoding UTF8
}

# --- WebAssembly (Emscripten) modu ---
if ($Web) {
    $emsdk = Get-ConfigVar "EMSDK_PATH"
    $emccExe = $null
    if ($emsdk -and (Test-Path (Join-Path $emsdk "upstream\emscripten\emcc.bat"))) {
        $emccExe = (Resolve-Path (Join-Path $emsdk "upstream\emscripten\emcc.bat")).Path
    } else {
        $cmdEmcc = Get-Command "emcc.bat" -ErrorAction SilentlyContinue
        if (-not $cmdEmcc) { $cmdEmcc = Get-Command "emcc" -ErrorAction SilentlyContinue }
        if ($cmdEmcc) { $emccExe = $cmdEmcc.Source }
    }
    if (-not $emccExe) {
        Write-Error "[HATA] WebAssembly derlemesi için 'emcc' (Emscripten) bulunamadı. EMSDK_PATH tanımlayın veya GitHub Actions iş akışını kullanın."
    }

    $webLib = Get-ConfigVar "RAYLIB_WEB_LIB"
    if (-not $webLib) {
        $rp = Get-ConfigVar "RAYLIB_PATH"
        if ($rp -and (Test-Path (Join-Path $rp "src\libraylib.a"))) { $webLib = Join-Path $rp "src\libraylib.a" }
        elseif (Test-Path "C:\raylib\raylib\src\libraylib.a") { $webLib = "C:\raylib\raylib\src\libraylib.a" }
    }
    if (-not $webLib -or -not (Test-Path $webLib)) {
        Write-Error "[HATA] WebAssembly için derlenmiş libraylib.a bulunamadı (RAYLIB_WEB_LIB ile belirtin)."
    }

    if ($Source.Count -eq 0) {
        $defaultMain = Join-Path $RepoRoot "main.c"
        if (Test-Path $defaultMain) { $Source = @($defaultMain) }
        else { Write-Error "[HATA] Derlenecek .c dosyası bulunamadı." }
    }

    $absSources = @($Source | ForEach-Object { (Resolve-Path $_).Path })
    $firstDir = Split-Path -Parent $absSources[0]
    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($absSources[0])
    if ([string]::IsNullOrWhiteSpace($Output)) {
        $Output = Join-Path $firstDir "build\web\$baseName.html"
    } elseif (-not $Output.EndsWith(".html", [System.StringComparison]::OrdinalIgnoreCase)) {
        $Output = "$Output.html"
    }
    $outParent = Split-Path -Parent $Output
    if (-not (Test-Path $outParent)) { New-Item -ItemType Directory -Path $outParent -Force | Out-Null }

    $webInc = Split-Path -Parent $webLib
    $webArgs = @($absSources) + @("-o", $Output, "-Os", "-Wall", "-std=c99", "-DPLATFORM_WEB", "-I$webInc", "-I$firstDir", "-sUSE_GLFW=3", "-sINITIAL_MEMORY=67108864", "-sALLOW_MEMORY_GROWTH=1", $webLib)
    foreach ($asset in @("img", "assets", "resources")) {
        $assetPath = Join-Path $firstDir $asset
        if (Test-Path $assetPath) {
            $webArgs += @("--preload-file", "$assetPath@$asset")
        }
    }

    Write-Host "[DERLEME-WEB] Hedef: $Output"
    & $emccExe @webArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "[BAŞARILI] Oluşturuldu: $Output"
    exit 0
}

# --- Masaüstü Windows tespiti ---
$Toolchain = Resolve-DesktopToolchain
$GccExe = $Toolchain.GccExe
$CompilerBin = Split-Path -Parent $GccExe
$env:PATH = "$CompilerBin;$env:PATH"
$RaylibInfo = $Toolchain.RaylibInfo
$GdbExe = Join-Path $CompilerBin "gdb.exe"
$JunctionBin = Ensure-DebuggerJunction -CompilerBinDir $CompilerBin

Update-CompileCommands -CompilerExe $GccExe -IncludeDir $RaylibInfo.IncludeDir

if ($Check) {
    $gccVer = ""
    try {
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $v = (& $GccExe -dumpversion 2>$null | Select-Object -First 1)
        if ($v) { $gccVer = " (GCC $($v.Trim()))" }
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $linkProbe = Test-ToolchainLinkCompatibility -CompilerExe $GccExe -RaylibInfo $RaylibInfo

    Write-Host "=== raylib Ortam Kontrol Raporu (Windows) ==="
    Write-Host "Derleyici (gcc) : $GccExe$gccVer"
    Write-Host "Hata Ayıklayıcı : $(if (Test-Path $GdbExe) { $GdbExe } else { 'Bulunamadı (yalnızca Çalıştır görevi kullanılabilir)' })"
    Write-Host "VS Code Bağlantı: $(if ($JunctionBin) { $JunctionBin } else { 'Oluşturulamadı' })"
    Write-Host "raylib Kaynağı  : $($RaylibInfo.SourceDesc)"
    Write-Host "Include Klasörü : $($RaylibInfo.IncludeDir)"
    Write-Host "Lib Klasörü     : $($RaylibInfo.LibDir)"
    Write-Host "rc.data Dosyası : $(if ($RaylibInfo.RcData) { $RaylibInfo.RcData } else { 'Yok (atlandı - sorun değil)' })"
    if (-not $NoCompileCommands) {
        Write-Host "IntelliSense    : $(Join-Path $RepoRoot 'compile_commands.json') güncellendi"
    }
    if ($linkProbe.Success) {
        Write-Host "Bağlama Testi   : Başarılı (derleyici ve raylib uyumlu)"
        exit 0
    } else {
        Write-Host "Bağlama Testi   : BAŞARISIZ (derleyici ile libraylib uyumsuz!)"
        if ($linkProbe.Output) {
            Write-Host $linkProbe.Output
        }
        Write-Error "Seçilen derleyici ($GccExe) ile raylib kütüphanesi ($($RaylibInfo.LibDir)) birlikte bağlanamıyor. 'raylib.local.env' içinde uyumlu COMPILER_PATH ve RAYLIB_PATH belirtin."
    }
}

# Kaynak dosyaları topla
if (-not [string]::IsNullOrWhiteSpace($AllDir)) {
    if (-not (Test-Path $AllDir)) { Write-Error "[HATA] Klasör bulunamadı: $AllDir" }
    $Source = @(Get-ChildItem -Path $AllDir -Filter "*.c" -File | Sort-Object Name | ForEach-Object { $_.FullName })
}

if ($Source.Count -eq 0) {
    $defaultMain = Join-Path $RepoRoot "main.c"
    if (Test-Path $defaultMain) {
        $Source = @($defaultMain)
    } else {
        Write-Error "[HATA] Derlenecek .c dosyası belirtilmedi ve kök klasörde main.c yok."
    }
}

$AbsSources = @($Source | ForEach-Object {
    if (-not (Test-Path $_)) { Write-Error "[HATA] Kaynak dosya bulunamadı: $_" }
    (Resolve-Path $_).Path
})

$FirstSrcDir = if (-not [string]::IsNullOrWhiteSpace($AllDir)) { (Resolve-Path $AllDir).Path } else { Split-Path -Parent $AbsSources[0] }
$BaseName = if (-not [string]::IsNullOrWhiteSpace($AllDir)) { Split-Path -Leaf $FirstSrcDir } else { [System.IO.Path]::GetFileNameWithoutExtension($AbsSources[0]) }

if ([string]::IsNullOrWhiteSpace($Output)) {
    $Output = Join-Path $FirstSrcDir "build\$BaseName.exe"
}

$OutDir = Split-Path -Parent $Output
if (-not (Test-Path $OutDir)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

# Derleme argümanları
$CompileArgs = New-Object System.Collections.Generic.List[string]
foreach ($s in $AbsSources) { $CompileArgs.Add($s) }
$CompileArgs.Add("-o")
$CompileArgs.Add($Output)
$CompileArgs.Add("-Wall")
$CompileArgs.Add("-std=c99")
$CompileArgs.Add("-Wno-missing-braces")
$CompileArgs.Add("-DPLATFORM_DESKTOP")

if ($NormalizedMode -eq "debug") {
    # Debug modunda konsol penceresi açık kalır (printf ve TraceLog çıktıları görünsün diye)
    $CompileArgs.Add("-g")
    $CompileArgs.Add("-O0")
} else {
    # Release modunda optimize edilir ve Windows GUI alt sistemi kullanılır
    $CompileArgs.Add("-s")
    $CompileArgs.Add("-O1")
    $CompileArgs.Add("-Wl,--subsystem,windows")
}

if ($RaylibInfo.RcData) {
    $CompileArgs.Add($RaylibInfo.RcData)
}

$CompileArgs.Add("-I$($RaylibInfo.IncludeDir)")
$CompileArgs.Add("-I$FirstSrcDir")
$CompileArgs.Add("-L$($RaylibInfo.LibDir)")
$CompileArgs.Add("-lraylib")
$CompileArgs.Add("-lopengl32")
$CompileArgs.Add("-lgdi32")
$CompileArgs.Add("-lwinmm")

Write-Host "[DERLEME] Mod: $NormalizedMode | Derleyici: $GccExe | Hedef: $Output"
& $GccExe @CompileArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

# Dinamik raylib (.dll) kullanılıyorsa çalıştırılabilir dosyanın yanına kopyalamayı dene
foreach ($dllName in @("raylib.dll", "libraylib.dll")) {
    foreach ($dllDir in @($RaylibInfo.LibDir, $CompilerBin)) {
        $dllCandidate = Join-Path $dllDir $dllName
        if (Test-Path $dllCandidate) {
            Copy-Item -Path $dllCandidate -Destination (Join-Path $OutDir $dllName) -Force
            break
        }
    }
}

Write-Host "[BAŞARILI] Oluşturuldu: $Output"

if ($Run) {
    Write-Host "[ÇALIŞTIRMA] Çalışma klasörü: $FirstSrcDir"
    Push-Location $FirstSrcDir
    try {
        & $Output
    } finally {
        Pop-Location
    }
}
