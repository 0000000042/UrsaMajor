# UrsaMajor（AI图像鉴别器）一键部署 · Windows 10/11 64 位
# 不需要 Python，不需要管理员权限。装到 %USERPROFILE%\DFY\UrsaMajor，并在桌面和开始菜单建快捷方式。
# 再运行一次 = 更新/修复（已下载的文件会跳过，断了的下载会续传）。
$ErrorActionPreference = 'Stop'
$localSource = Join-Path $PSScriptRoot 'src\clipdet_app.py'
if (Test-Path -LiteralPath $localSource) {
  & (Join-Path $PSScriptRoot 'tools\run_source.ps1') @args
  exit $LASTEXITCODE
}
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$Owner = '0000000042'; $Repo = 'UrsaMajor'; $Tag = 'v1.1.0'
$ArchiveHash = 'DF1B98FA7087189349A9AE64EDE44863D032828D024275BB196004DF7F5FAF49'
$Name  = 'UrsaMajor AI图像鉴别器'
$Root  = Join-Path $env:USERPROFILE 'DFY'
$Dest  = Join-Path $Root $Repo
$Base  = "https://github.com/$Owner/$Repo/releases/download/$Tag"
$NeedGB = 3

function Say($m, $c = 'Cyan') { Write-Host $m -ForegroundColor $c }
function Fetch([string]$Url, [string]$Out) {
  if (Test-Path -LiteralPath $Out) { Say "  已有 $(Split-Path $Out -Leaf)，跳过" 'DarkGray'; return }
  $dir = Split-Path $Out
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $part = "$Out.part"
  Say "  下载 $(Split-Path $Out -Leaf)"
  $curl = Join-Path $env:WINDIR 'System32\curl.exe'
  $ok = $false
  if (Test-Path $curl) {
    & $curl -L --fail --retry 5 --retry-delay 3 -C - -# -o $part $Url
    $ok = ($LASTEXITCODE -eq 0)
  }
  if (-not $ok) { Invoke-WebRequest -Uri $Url -OutFile $part -UseBasicParsing }
  Move-Item -Force -LiteralPath $part -Destination $Out
}
function ArchiveMatches([string]$File) {
  $sha = [Security.Cryptography.SHA256]::Create()
  $stream = [IO.File]::OpenRead($File)
  try {
    return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') -eq $ArchiveHash
  } finally { $stream.Dispose(); $sha.Dispose() }
}
function Unzip([string]$Zip, [string]$To) {
  Say "  解压 $(Split-Path $Zip -Leaf)"
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead($Zip)
  try {
    foreach ($e in $z.Entries) {
      $p = Join-Path $To $e.FullName
      if ($e.FullName.EndsWith('/')) { New-Item -ItemType Directory -Force -Path $p | Out-Null; continue }
      $d = Split-Path $p; if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $p, $true)
    }
  } finally { $z.Dispose() }
}
# 用 Unicode 版 IShellLinkW 建快捷方式：WScript.Shell 走系统 ANSI 代码页，非中文 Windows 上存不了中文名
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices; using System.Text;
[ComImport, Guid("00021401-0000-0000-C000-000000000046")] class DfyCShellLink { }
[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
interface IDfyShellLinkW {
  void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder f, int c, IntPtr d, uint fl);
  void GetIDList(out IntPtr p); void SetIDList(IntPtr p);
  void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int c);
  void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string s);
  void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int c);
  void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string s);
  void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int c);
  void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string s);
  void GetHotkey(out short h); void SetHotkey(short h);
  void GetShowCmd(out int c); void SetShowCmd(int c);
  void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int c, out int i);
  void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string s, int i);
  void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string s, uint r);
  void Resolve(IntPtr h, uint f);
  void SetPath([MarshalAs(UnmanagedType.LPWStr)] string s);
}
[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("0000010b-0000-0000-C000-000000000046")]
interface IDfyPersistFile {
  void GetClassID(out Guid g); [PreserveSig] int IsDirty();
  void Load([MarshalAs(UnmanagedType.LPWStr)] string f, uint m);
  void Save([MarshalAs(UnmanagedType.LPWStr)] string f, bool r);
  void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f);
  void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
}
public static class DfyLnk {
  public static void Make(string lnk, string target, string wd, string icon) {
    var l = (IDfyShellLinkW)new DfyCShellLink();
    l.SetPath(target); l.SetWorkingDirectory(wd);
    if (!String.IsNullOrEmpty(icon)) l.SetIconLocation(icon, 0);
    ((IDfyPersistFile)l).Save(lnk, true);
  }
}
"@
function Shortcut([string]$Title, [string]$Target, [string]$Icon) {
  $dirs = @([Environment]::GetFolderPath('Desktop'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'DFY'))
  foreach ($d in $dirs) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    $wd = if (Test-Path -LiteralPath $Target -PathType Container) { $Target } else { Split-Path $Target }
    [DfyLnk]::Make((Join-Path $d "$Title.lnk"), $Target, $wd, $Icon)
  }
}

try {
  Say "== $Name 一键部署 / one-click install ==" 'Green'
  Say "安装位置 / Install to: $Dest"
  $drive = (Get-Item $env:USERPROFILE).PSDrive
  $free = [math]::Round((Get-PSDrive $drive.Name).Free / 1GB, 1)
  if ($free -lt $NeedGB) { throw "磁盘空间不够：需要约 $NeedGB GB，现在只剩 $free GB。" }
  New-Item -ItemType Directory -Force -Path $Dest | Out-Null
  $dl = Join-Path $Dest '_download'

  $localArchive = Join-Path $PSScriptRoot 'UrsaMajor-win64.zip'
  if (Test-Path -LiteralPath $localArchive -PathType Leaf) {
    $archive = $localArchive
    if (-not (ArchiveMatches $archive)) { throw "SHA-256 mismatch: $archive" }
  } else {
    $archive = Join-Path $dl "UrsaMajor-$Tag-win64.zip"
    if (-not ((Test-Path -LiteralPath $archive) -and (ArchiveMatches $archive))) {
      if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
      Fetch "$Base/UrsaMajor-win64.zip" $archive
      if (-not (ArchiveMatches $archive)) { throw "SHA-256 mismatch: $archive" }
    }
  }
  Unzip $archive $Dest
  $Launch = Join-Path $Dest 'UrsaMajor.exe'
  if ($args -notcontains '-NoShortcuts') { Shortcut $Name $Launch $Launch }
  Say "安装完成 / Installed: $Dest" 'Green'
  if ($args -notcontains '-NoLaunch') { Start-Process -FilePath $Launch -WorkingDirectory $Dest }
  exit 0
} catch {
  Say ''
  Say "部署失败 / Install failed: $($_.Exception.Message)" 'Red'
  Say '常见原因：网络断了（再双击一次会续传）、杀毒软件拦截、磁盘满了。 / Network, antivirus or disk full: just run it again, downloads resume.' 'Yellow'
  Say "还不行就截图这个窗口，到 https://github.com/$Owner/$Repo/issues 提问。" 'Yellow'
  exit 1
}
