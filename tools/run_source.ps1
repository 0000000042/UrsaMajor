# Launch the checkout from source. An offline suite (..\runtime\python.exe) already contains every dependency;
# otherwise a .venv gets onnxruntime-directml: DirectML on a discrete GPU, the CPU everywhere else.
$ErrorActionPreference = 'Stop'
function Read-Digest([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($hash.ComputeHash($stream))).Replace('-', '') }
    finally { $hash.Dispose(); $stream.Dispose() }
}
$root = Split-Path $PSScriptRoot
$parent = Split-Path $root
$source = Join-Path $root 'src\clipdet_app.py'
$suitePython = Join-Path $parent 'runtime\python.exe'
$suiteModel = Join-Path $parent 'models\clipdet'
$sourcePython = Join-Path $root '.venv\Scripts\python.exe'
$env:PYTHONUTF8 = '1'
$env:PYTHONNOUSERSITE = '1'
$env:OPENBLAS_NUM_THREADS = '1'
if (Test-Path -LiteralPath $suitePython) {
    $python = $suitePython
    $env:PYTHONHOME = Split-Path $suitePython
    $env:PYTHONPATH = ''
} else {
    $python = $sourcePython
    if (-not (Test-Path -LiteralPath $python)) {
        $venv = Join-Path $root '.venv'
        if ($env:URSAMAJOR_PYTHON) {
            & $env:URSAMAJOR_PYTHON -m venv $venv
        } elseif (Get-Command py -ErrorAction SilentlyContinue) {
            & py -3.12 -m venv $venv
            if ($LASTEXITCODE) { & py -3 -m venv $venv }
        } else {
            & python -m venv $venv
        }
        if ($LASTEXITCODE) { throw 'Install Python 3.11-3.14 x64 with Tk, or use the offline suite.' }
    }
    # exit 2: an older checkout installed the CPU-only onnxruntime, which cannot coexist with onnxruntime-directml
    $check = @'
import importlib.metadata as m, importlib.util as u, sys
def has(dist):
    try: return bool(m.version(dist))
    except m.PackageNotFoundError: return False
if has('onnxruntime'): sys.exit(2)
sys.exit(0 if has('onnxruntime-directml') and all(u.find_spec(n) for n in ('tkinter', 'numpy', 'PIL', 'onnxruntime')) else 1)
'@
    & $python -c $check
    $state = $LASTEXITCODE
    if ($state -eq 2) { & $python -m pip uninstall -y onnxruntime }
    if ($state) {
        & $python -m pip install -r (Join-Path $root 'requirements.txt')
        if ($LASTEXITCODE) { throw 'Could not install the dependencies (requirements.txt).' }
    }
}
$thumbnailOnly = $args -contains '--thumbnail-only'
$cliThumbnail = $false
for ($i = 0; $i -lt $args.Count; $i++) {
    if (($args[$i] -eq '--model' -and $args[$i+1] -eq 'thumbnail') -or $args[$i] -eq '--model=thumbnail') {
        $cliThumbnail = $true
    }
}
if ($thumbnailOnly) { $env:URSAMAJOR_DEFAULT_MODEL = 'thumbnail' }
if (-not ($thumbnailOnly -or $cliThumbnail -or $args -contains '--help')) {
    # One copy per computer, shared with the UrsaMajor and Sextans installers (deploy.ps1, dfy-model-store)
    $store = Join-Path $env:USERPROFILE 'DFY\shared\clipdet-v1'
    $dir = $env:URSAMAJOR_MODEL_DIR
    if (-not $dir) {
        $dir = $store
        foreach ($candidate in @($suiteModel, $store, (Join-Path $root 'src\模型'), (Join-Path $root '模型'),
                                 (Join-Path $env:USERPROFILE 'DFY\UrsaMajor\模型'))) {
            if (Test-Path -LiteralPath (Join-Path $candidate 'clipdet.onnx')) { $dir = $candidate; break }
        }
    }
    $env:URSAMAJOR_MODEL_DIR = $dir
    [void](New-Item -ItemType Directory -Force -Path $dir)
    # Verified files are remembered as "path|size|mtime" (same stamp as the installers), so the 1.2 GB is hashed once
    $stampFile = Join-Path $dir '.verified'
    $verified = @{}
    if (Test-Path -LiteralPath $stampFile) {
        foreach ($k in (Get-Content -LiteralPath $stampFile -Encoding UTF8)) { if ($k) { $verified[$k] = $true } }
    }
    $changed = $false
    $hashes = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'clipdet-v1.sha256.json') -Raw | ConvertFrom-Json
    $base = 'https://github.com/0000000042/UrsaMajor/releases/download/v1.0.0'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $curl = Join-Path $env:WINDIR 'System32\curl.exe'
    foreach ($asset in $hashes.PSObject.Properties) {
        $path = Join-Path $dir $asset.Name
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path
            $key = "$($item.FullName)|$($item.Length)|$($item.LastWriteTimeUtc.Ticks)"
            if ($verified.ContainsKey($key)) { continue }
            if ((Read-Digest $path) -eq $asset.Value) { $verified[$key] = $true; $changed = $true; continue }
            if ($dir -ne $store) {
                throw "Existing model differs from v1.0.0: $path. Select an empty URSAMAJOR_MODEL_DIR to download verified weights."
            }
            Remove-Item -LiteralPath $path -Force
        }
        Write-Host "Downloading $($asset.Name)"
        $tmp = "$path.part"                                   # fixed name, so curl can resume an interrupted download
        $ok = $false
        if (Test-Path -LiteralPath $curl) {
            & $curl -L --fail --retry 5 --retry-delay 3 -C - -# -o $tmp "$base/$($asset.Name)"
            $ok = ($LASTEXITCODE -eq 0)
        }
        if (-not $ok) { Invoke-WebRequest -UseBasicParsing -Uri "$base/$($asset.Name)" -OutFile $tmp }
        if ((Read-Digest $tmp) -ne $asset.Value) { Remove-Item -LiteralPath $tmp -Force; throw "Checksum failed: $($asset.Name)" }
        Move-Item -LiteralPath $tmp -Destination $path
        $item = Get-Item -LiteralPath $path
        $verified["$($item.FullName)|$($item.Length)|$($item.LastWriteTimeUtc.Ticks)"] = $true; $changed = $true
    }
    if ($changed) { try { Set-Content -LiteralPath $stampFile -Value @($verified.Keys) -Encoding UTF8 } catch {} }
}
$arguments = @($args | Where-Object { $_ -ne '--thumbnail-only' })
& $python $source @arguments
exit $LASTEXITCODE
