# Fails unless the licence an installer asks people to agree to is the
# repository's own, word for word.
#
#   check-licence.ps1 -Msi artifacts\fun.msi
param([Parameter(Mandatory)][string]$Msi)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$installer = New-Object -ComObject WindowsInstaller.Installer
$call = [Reflection.BindingFlags]::InvokeMethod
$get = [Reflection.BindingFlags]::GetProperty
$path = (Resolve-Path $Msi).Path
$database = $installer.GetType().InvokeMember('OpenDatabase', $call, $null, $installer, @($path, 0))
$query = "SELECT ``Text`` FROM ``Control`` WHERE ``Type`` = 'ScrollableText'"
$view = $database.GetType().InvokeMember('OpenView', $call, $null, $database, @($query))
$view.GetType().InvokeMember('Execute', $call, $null, $view, $null) | Out-Null

$expected = ([IO.File]::ReadAllText((Join-Path $root 'LICENSE')) -replace '\s+', ' ').Trim()
$reader = New-Object Windows.Forms.RichTextBox
$found = 0
while ($record = $view.GetType().InvokeMember('Fetch', $call, $null, $view, $null)) {
  $reader.Rtf = $record.GetType().InvokeMember('StringData', $get, $null, $record, @(1))
  $shown = ($reader.Text -replace '\s+', ' ').Trim()
  if ($shown -cne $expected) {
    throw "The installer's licence isn't LICENSE. It starts: $($shown.Substring(0, [Math]::Min(80, $shown.Length)))"
  }
  $found++
}
if ($found -eq 0) { throw 'The installer shows no licence.' }
Write-Host "The installer shows the repository's licence."
