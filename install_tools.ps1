$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = $PSScriptRoot
$tools = Join-Path $root 'tools'
$log = Join-Path $root 'install_tools.log'
Set-Content -Path $log -Value 'START' -Encoding UTF8

function Log([string]$m) {
    Add-Content -Path $log -Value $m -Encoding UTF8
    Write-Host $m
}

function Download([string]$url, [string]$out) {
    if (Test-Path $out) {
        if ((Get-Item $out).Length -gt 1000000) {
            Log "Already downloaded: $out"
            return
        }
    }
    Log "Downloading: $url"
    & curl.exe -L --fail --retry 5 --retry-delay 3 --connect-timeout 30 --silent --show-error -o $out $url
    if ($LASTEXITCODE -ne 0) { throw "curl failed ($LASTEXITCODE) for $url" }
    Log ("Downloaded bytes: " + (Get-Item $out).Length)
}

try {
    New-Item -ItemType Directory -Force -Path $tools | Out-Null

    $jdkZip = Join-Path $tools 'jdk17.zip'
    Download 'https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse' $jdkZip

    $jdkDir = Join-Path $tools 'jdk17'
    if (-not (Test-Path $jdkDir)) {
        Log 'Extracting JDK...'
        New-Item -ItemType Directory -Force -Path $jdkDir | Out-Null
        & tar.exe -xf $jdkZip -C $jdkDir
        if ($LASTEXITCODE -ne 0) { throw "JDK extract failed: $LASTEXITCODE" }
    }
    $javac = Get-ChildItem $jdkDir -Recurse -Filter 'javac.exe' | Select-Object -First 1
    if (-not $javac) { throw 'javac.exe not found after extracting JDK' }
    $jdkHome = Split-Path (Split-Path $javac.FullName -Parent) -Parent
    Log "JDK home: $jdkHome"

    $cliZip = Join-Path $tools 'cmdline-tools.zip'
    Download 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip' $cliZip

    $sdk = Join-Path $tools 'android-sdk'
    $latest = Join-Path $sdk 'cmdline-tools\latest'
    if (-not (Test-Path (Join-Path $latest 'bin\sdkmanager.bat'))) {
        Log 'Extracting Android command-line tools...'
        $tmp = Join-Path $tools 'cmdline-tools-tmp'
        if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        & tar.exe -xf $cliZip -C $tmp
        if ($LASTEXITCODE -ne 0) { throw "cmdline-tools extract failed: $LASTEXITCODE" }
        New-Item -ItemType Directory -Force -Path (Split-Path $latest -Parent) | Out-Null
        Move-Item -Force (Join-Path $tmp 'cmdline-tools') $latest
    }
    $sdkmanager = Join-Path $latest 'bin\sdkmanager.bat'
    if (-not (Test-Path $sdkmanager)) { throw "sdkmanager not found: $sdkmanager" }

    $env:JAVA_HOME = $jdkHome
    $env:Path = "$jdkHome\bin;$env:Path"

    Log 'Accepting Android licenses...'
    $answers = ("y`r`n" * 40)
    $answers | & $sdkmanager "--sdk_root=$sdk" --licenses 2>&1 | ForEach-Object { Add-Content -Path (Join-Path $root 'sdkmanager.log') -Value $_ -Encoding UTF8 }

    Log 'Installing platforms;android-34 and build-tools;34.0.0...'
    & $sdkmanager "--sdk_root=$sdk" 'platforms;android-34' 'build-tools;34.0.0' 2>&1 | ForEach-Object { Add-Content -Path (Join-Path $root 'sdkmanager.log') -Value $_ -Encoding UTF8 }
    if ($LASTEXITCODE -ne 0) { throw "sdkmanager install failed: $LASTEXITCODE" }

    $aj = Join-Path $sdk 'platforms\android-34\android.jar'
    $aapt2 = Join-Path $sdk 'build-tools\34.0.0\aapt2.exe'
    $d8 = Join-Path $sdk 'build-tools\34.0.0\d8.bat'
    $apksigner = Join-Path $sdk 'build-tools\34.0.0\apksigner.bat'
    foreach ($p in @($aj, $aapt2, $d8, $apksigner)) {
        if (-not (Test-Path $p)) { throw "Required component missing: $p" }
        Log "OK: $p"
    }
    Log 'ALL_TOOLS_READY'
} catch {
    Log ("ERROR: " + $_.Exception.Message)
    Log ("STACK: " + $_.ScriptStackTrace)
    exit 1
}