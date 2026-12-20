$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$root="$env:windir\Microsoft.NET\Framework64\v4.0.30319"
$refs=@('Foundation','Media','Graphics','Storage','Globalization')|ForEach-Object { "/r:$env:windir\System32\WinMetadata\Windows.$_.winmd"}
& "$root/csc.exe" /nologo /codepage:65001 "/r:$root\System.Runtime.dll" "/r:$root\System.Runtime.WindowsRuntime.dll" $refs /out:ReadNote.exe ReadNote.cs

if ($LASTEXITCODE) {throw 'OCR build failed'}
dart compile exe check_note.dart -o CheckNote.exe
if ($LASTEXITCODE) {throw 'Note checker build failed'}
