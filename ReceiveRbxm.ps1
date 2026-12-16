# Receiving half of the bridge: waits on localhost for one POST from Studio carrying
# one or more instances, writes each to its output path as a binary .rbxm, then exits.
# The sending half is SendRbxm.luau, run in Studio through the Roblox Studio MCP's
# execute_luau, with its Targets listed in the same order as the paths here.
#
# The body is one base64 file per line (base64 because an rbxm is binary). Nothing is
# written unless the request holds exactly one file per path and every file is a
# binary rbxm ("<roblox!" header), so a bad request can't leave half the files changed.
# The paths only ever come from this command line, never from Studio.
#
# -Combine: every target goes into the one output path, as a single .rbxm with several
# top-level instances. Set Combine = true in SendRbxm.luau too. Rojo only reads .rbxm
# files with one top-level instance, so use this for archives or sharing, not src/.
#
# Usage:
#   powershell -NoProfile -File ReceiveRbxm.ps1 <out1.rbxm> [<out2.rbxm> ...] [-Port 34999] [-TimeoutSeconds 120]
#   powershell -NoProfile -File ReceiveRbxm.ps1 -Combine <out.rbxm>
[CmdletBinding(PositionalBinding = $false)]
param(
	[int]$Port = 34999,
	[int]$TimeoutSeconds = 120,
	[switch]$Combine,
	[Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$OutPaths
)

if ($Combine -and $OutPaths.Count -ne 1) {
	Write-Output "-Combine takes exactly one output path, got $($OutPaths.Count)"
	exit 1
}

# Resolve against PowerShell's current folder (.NET's can differ from it).
$FullPaths = @($OutPaths | ForEach-Object { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($_) })

$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add("http://localhost:$Port/")
$Listener.Start()
if ($Combine) {
	Write-Output "listening on $Port for one combined file"
} else {
	Write-Output "listening on $Port for $($FullPaths.Count) file(s)"
}

function Send-Reply($Context, [int]$Status, [string]$Text) {
	$Context.Response.StatusCode = $Status
	$Bytes = [Text.Encoding]::UTF8.GetBytes($Text)
	$Context.Response.ContentType = "text/plain; charset=utf-8"
	$Context.Response.ContentLength64 = $Bytes.Length
	$Context.Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
	$Context.Response.Close()
}

function Test-Rbxm([byte[]]$Bytes) {
	return $Bytes.Length -ge 8 -and [Text.Encoding]::ASCII.GetString($Bytes, 0, 8) -eq "<roblox!"
}

try {
	# Give up after a while, so a send that never arrives doesn't leave this running.
	$Pending = $Listener.BeginGetContext($null, $null)
	if (-not $Pending.AsyncWaitHandle.WaitOne($TimeoutSeconds * 1000)) {
		Write-Output "timed out after $TimeoutSeconds s; nothing written"
		exit 1
	}
	$Context = $Listener.EndGetContext($Pending)
	$Reader = New-Object System.IO.StreamReader($Context.Request.InputStream)
	$Lines = @($Reader.ReadToEnd() -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })

	if ($Lines.Count -ne $FullPaths.Count) {
		# The usual cause is Combine set on one side only.
		$Hint = ""
		if ($Combine) {
			$Hint = " (set Combine = true in SendRbxm.luau)"
		} elseif ($Lines.Count -eq 1) {
			$Hint = " (if Combine is on in SendRbxm.luau, run this with -Combine)"
		}
		$Message = "rejected: expected $($FullPaths.Count) file(s), got $($Lines.Count)$Hint; nothing written"
		Send-Reply $Context 400 $Message
		Write-Output $Message
		exit 1
	}

	# Decode and check everything before writing anything.
	$Files = @()
	for ($Index = 0; $Index -lt $Lines.Count; $Index++) {
		try {
			$Bytes = [Convert]::FromBase64String($Lines[$Index])
		} catch {
			$Bytes = [byte[]]@()
		}
		if (-not (Test-Rbxm $Bytes)) {
			Send-Reply $Context 400 "rejected: file $($Index + 1) isn't a binary rbxm; nothing written"
			Write-Output "rejected: file $($Index + 1) isn't a binary rbxm; nothing written"
			exit 1
		}
		$Files += , $Bytes
	}

	$Written = @()
	for ($Index = 0; $Index -lt $Files.Count; $Index++) {
		[System.IO.File]::WriteAllBytes($FullPaths[$Index], $Files[$Index])
		$Written += "$($Files[$Index].Length) bytes -> $($FullPaths[$Index])"
		Write-Output "wrote $($Files[$Index].Length) bytes to $($FullPaths[$Index])"
	}
	Send-Reply $Context 200 ("ok`n" + ($Written -join "`n"))
} finally {
	$Listener.Stop()
}
