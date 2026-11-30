# Launch the optimized checkout. A shared suite already contains all dependencies.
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
        if ($LASTEXITCODE) { throw 'Install Python 3.12 x64 with Tk, or use the offline suite.' }
    }
    & $python -c "import importlib.util as u, sys; sys.exit(not all(u.find_spec(n) for n in ('tkinter','numpy','PIL','onnxruntime')))"
    if ($LASTEXITCODE) {
        & $python -m pip install -r (Join-Path $root 'requirements.txt')
        if ($LASTEXITCODE) { throw 'Could not install Windows CPU dependencies.' }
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
    $dir = $env:URSAMAJOR_MODEL_DIR
    if (-not $dir) {
        $installed = Join-Path $env:USERPROFILE 'DFY\UrsaMajor\模型'
        $dir = Join-Path $root 'models'
        foreach ($candidate in @($suiteModel, (Join-Path $root 'src\模型'), (Join-Path $root '模型'), $installed)) {
            if (Test-Path -LiteralPath (Join-Path $candidate 'clipdet.onnx')) {
                $dir = $candidate
                break
            }
        }
    }
    $env:URSAMAJOR_MODEL_DIR = $dir
    $hashes = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'clipdet-v1.sha256.json') -Raw | ConvertFrom-Json
    $base = 'https://github.com/0000000042/UrsaMajor/releases/download/v1.0.0'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    [void](New-Item -ItemType Directory -Force -Path $dir)
    foreach ($asset in $hashes.PSObject.Properties) {
        $path = Join-Path $dir $asset.Name
        if (Test-Path -LiteralPath $path) {
            if ((Read-Digest $path) -eq $asset.Value) { continue }
            throw "Existing model differs from v1.0.0: $path. Select an empty URSAMAJOR_MODEL_DIR to download verified weights."
        }
        Write-Host "Downloading $($asset.Name)"
        $tmp = Join-Path $dir ([guid]::NewGuid().ToString() + '.part')
        try {
            Invoke-WebRequest -UseBasicParsing -Uri "$base/$($asset.Name)" -OutFile $tmp
            if ((Read-Digest $tmp) -ne $asset.Value) { throw "Checksum failed: $($asset.Name)" }
            Move-Item -LiteralPath $tmp -Destination $path
        } finally {
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp }
        }
    }
}
$arguments = @($args | Where-Object { $_ -ne '--thumbnail-only' })
& $python $source @arguments
exit $LASTEXITCODE
