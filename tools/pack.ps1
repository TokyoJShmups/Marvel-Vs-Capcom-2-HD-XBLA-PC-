# pack.ps1 -Launcher <launcher.exe> -Runtime <folder> -Out <RayStormHD.exe> -BuildId <id>
# Appends the runtime (the program and its DLLs) to the launcher as one payload, in the format
# launcher.cpp reads:
#   [entries...] [u64 payload_offset] [build_id] [u32 build_id_len] ["RSPAYLD1"]
#   entry = [u32 name_len][name utf8][u64 size][data]
param(
  [Parameter(Mandatory)] [string] $Launcher,
  [Parameter(Mandatory)] [string] $Runtime,
  [Parameter(Mandatory)] [string] $Out,
  [Parameter(Mandatory)] [string] $BuildId
)
$ErrorActionPreference = 'Stop'

$stream = [System.IO.File]::Create($Out)
try {
  $w = New-Object System.IO.BinaryWriter($stream)
  $w.Write([System.IO.File]::ReadAllBytes((Resolve-Path $Launcher)))
  $start = [uint64]$stream.Position
  $files = Get-ChildItem -Path $Runtime -File | Where-Object { $_.Extension -in '.exe', '.dll' } | Sort-Object Name
  foreach ($f in $files) {
    $name = [System.Text.Encoding]::UTF8.GetBytes($f.Name)
    $data = [System.IO.File]::ReadAllBytes($f.FullName)
    $w.Write([uint32]$name.Length)
    $w.Write($name)
    $w.Write([uint64]$data.Length)
    $w.Write($data)
    Write-Host ("  {0}: {1} bytes" -f $f.Name, $data.Length)
  }
  $id = [System.Text.Encoding]::UTF8.GetBytes($BuildId)
  $w.Write([uint64]$start)
  $w.Write($id)
  $w.Write([uint32]$id.Length)
  $w.Write([System.Text.Encoding]::ASCII.GetBytes('RSPAYLD1'))
  $w.Flush()
} finally {
  $stream.Close()
}
Write-Host ("wrote {0}: {1} bytes" -f $Out, (Get-Item $Out).Length)
