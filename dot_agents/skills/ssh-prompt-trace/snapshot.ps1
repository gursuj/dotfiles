# Read-only snapshot of processes that can trigger a passphrase prompt.
# Run while the prompt is open: the blocked ssh/git die once it is answered.
$wanted = '^(git|ssh|ssh-add|gpg|gpg-agent|pinentry-w32|pinentry)\.exe$'
$all = @{}
Get-CimInstance Win32_Process | ForEach-Object { $all[[int]$_.ProcessId] = $_ }

"now $((Get-Date).ToString('HH:mm:ss'))"
$hits = $all.Values | Where-Object { $_.Name -match $wanted } | Sort-Object CreationDate
if (-not $hits) { "no git/ssh/gpg/pinentry processes alive. The prompt is probably gone."; return }

foreach ($p in $hits) {
  $chain = @()
  $id = [int]$p.ParentProcessId
  for ($d = 0; $d -lt 4 -and $id -and $all.ContainsKey($id); $d++) {
    $chain += $all[$id].Name
    $id = [int]$all[$id].ParentProcessId
  }
  if (-not $chain) { $chain = @('(parent exited)') }
  $cmd = ([string]$p.CommandLine -replace '\s+', ' ')
  if ($cmd.Length -gt 220) { $cmd = $cmd.Substring(0, 220) + '...' }
  '{0:HH:mm:ss} {1} pid={2} parents=[{3}]' -f $p.CreationDate, $p.Name, $p.ProcessId, ($chain -join ' < ')
  "    $cmd"
}
