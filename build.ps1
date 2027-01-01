param(
    [string]$Destination,
    [int]$Width = 0,
    [int]$Height = 0,
    [string]$LLVM = "$env:ProgramFiles\Microsoft Visual Studio\18\Community\VC\Tools\Llvm\x64\bin",
    [string]$ManifestTool = "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.0.26100.0\x64\mt.exe",
    [string]$GameDirectory = (Split-Path -Parent $PSScriptRoot),
    [switch]$SkipConfig
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $GameDirectory).ProviderPath
if (!$Destination) { $Destination = $root }
$Destination = (Resolve-Path -LiteralPath $Destination).ProviderPath
$source = Join-Path $root 'MINIGOLF.EXE'
$assemblyOptions = @()
$filename = 'MGM-Fixes.exe'
if ($Width -or $Height) {
    if ($Width -lt 640 -or $Height -lt 480 -or $Width -gt 16384 -or $Height -gt 16384 -or 3*$Width -lt 4*$Height) {
        throw 'Use a resolution from 640x480 to 16384x16384 with an aspect ratio of 4:3 or wider.'
    }
    $assemblyOptions = @("-Wa,-defsym,fixedWidth=$Width", "-Wa,-defsym,fixedHeight=$Height")
    $filename = "MGM-Fixes-${Width}x${Height}.exe"
}
$output = Join-Path $Destination $filename
$config = Join-Path $Destination 'MGM-FIXES.CFG'
$scripts = Join-Path $Destination 'MGM-Fixes.rbx'
if (Test-Path -LiteralPath $output) { throw "File already exists at $output" }
if ((Get-FileHash -LiteralPath $source).Hash -ne 'E89C0A5BEB28466ADBE59ECC781E004596841260831ED85572B768FFC66073E5') {
    throw 'Unsupported version of MINIGOLF.EXE.'
}
if ((Get-FileHash -LiteralPath (Join-Path $root 'scripts.rbx')).Hash -ne 'D141AB481CD42E414D688AEB327B7E37A2CA2E13D204D6B00BEE6DA0DA43F088') {
    throw 'Unsupported version of scripts.rbx.'
}
$temp = [IO.Directory]::CreateDirectory((Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
$object = Join-Path $temp 'display.o'
$binary = Join-Path $temp 'display.bin'
$exe = Join-Path $temp 'MGM-Fixes.exe'
$pack = Join-Path $temp 'MGM-Fixes.rbx'
try {
    & node "$PSScriptRoot\preferences.cjs" "$root\scripts.rbx" $pack
    if ($LASTEXITCODE) { throw 'Failed to build the Preferences menu.' }
    if ((Test-Path -LiteralPath $scripts) -and (Get-FileHash -LiteralPath $scripts).Hash -ne (Get-FileHash -LiteralPath $pack).Hash) {
        throw "A different script archive already exists at $scripts"
    }
    & "$LLVM\clang.exe" -target i386-none-elf @assemblyOptions -c "$PSScriptRoot\display.s" -o $object
    if ($LASTEXITCODE) { throw 'Failed to assemble display.s.' }
    & "$LLVM\llvm-objcopy.exe" -O binary --only-section=.text $object $binary
    if ($LASTEXITCODE) { throw 'Failed to extract the .text section.' }
    $code = [IO.File]::ReadAllBytes($binary)
    $game = [IO.File]::ReadAllBytes($source)
    if ($code.Length -ne 0xe9e00) { throw 'Unexpected code size.' }
    # Extend the virtual size of .text within the existing space in the file.
    [BitConverter]::GetBytes([int]0xe8e00).CopyTo($game,0x1f8)
    # File offsets in .text match the relative virtual addresses in this build.
    foreach ($range in @(
        (0x109c,0x10df), (0x1890,0x18f9), (0x1900,0x1972), (0x23c0,0x23c4),
        (0x2662,0x2688),
        (0xb518,0xb522), (0x57460,0x574a4), (0xd8211,0xd82b8), (0xd82f5,0xd8316),
        (0xd96d1,0xd96ec), (0xd9800,0xd980b), (0xd98fc,0xd9904), (0xe97c0,0xe9e00)
    )) {
        $start, $end = $range
        [Array]::Copy($code, $start, $game, $start, ($end - $start))
    }
    # Both configuration strings have padding. Check that the new name and
    # its terminator fit without changing the next field.
    function Set-GameFilename([int]$Offset, [string]$Old, [string]$New) {
        $expected = $Old.PadRight($New.Length + 1, [char]0)
        $actual = [Text.Encoding]::ASCII.GetString($game,$Offset,$expected.Length)
        if (![string]::Equals($actual, $expected, [StringComparison]::Ordinal)) {
            throw "Unexpected filename at offset $Offset"
        }
        [Text.Encoding]::ASCII.GetBytes($New).CopyTo($game, $Offset)
    }
    Set-GameFilename 0xf25ec 'MINIGOLF.CFG' 'MGM-FIXES.CFG'
    Set-GameFilename 0xf32e5 'minigolf.cfg' 'mgm-fixes.cfg'
    Set-GameFilename 0x124768 'stderr.txt' 'f-errs.txt'
    Set-GameFilename 0x124774 'stdout.txt' 'f-game.txt'
    [IO.File]::WriteAllBytes($exe, $game)
    & $ManifestTool -nologo -manifest "$PSScriptRoot\display.manifest" "-outputresource:$exe;#1"
    if ($LASTEXITCODE) { throw 'Failed to embed the DPI manifest.' }
    if (!$SkipConfig -and !(Test-Path -LiteralPath $config)) {
        $sourceConfig = Join-Path $root 'MGM-WIDE.CFG'
        if (!(Test-Path -LiteralPath $sourceConfig -PathType Leaf)) {
            $sourceConfig = Join-Path $root 'MINIGOLF.CFG'
        }
        [IO.File]::Copy($sourceConfig, $config)
    }
    if (!(Test-Path -LiteralPath $scripts)) { [IO.File]::Copy($pack, $scripts) }
    [IO.File]::Copy($exe, $output)
    Write-Output $output
} finally {
    foreach ($file in @($object, $binary, $exe, $pack)) {
        [IO.File]::Delete($file)
    }
    [IO.Directory]::Delete($temp)
}
