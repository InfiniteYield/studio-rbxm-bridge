# Receiving half of the bridge: waits on localhost for one POST from Studio, writes it
# to OutPath as a binary .rbxm, then exits. The sending half is SendRbxm.luau, run in
# Studio through the Roblox Studio MCP's execute_luau.
#
# The body arrives as base64 text because an rbxm is binary. Anything that doesn't
# decode to a binary rbxm ("<roblox!" header) is refused, so a bad request can't
# overwrite a real file with junk.
#
# Usage: powershell -NoProfile -File ReceiveRbxm.ps1 -OutPath src/StarterGui/Inventory.rbxm [-Port 34999]
param(
	[Parameter(Mandatory = $true)][string]$OutPath,
	[int]$Port = 34999
)

$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add("http://localhost:$Port/")
$Listener.Start()
Write-Output "listening on $Port"
try {
	$Context = $Listener.GetContext()
	$Reader = New-Object System.IO.StreamReader($Context.Request.InputStream)
	$Body = $Reader.ReadToEnd()
	try {
		$Bytes = [Convert]::FromBase64String($Body.Trim())
	} catch {
		$Bytes = [byte[]]@()
	}

	$Header = if ($Bytes.Length -ge 8) { [Text.Encoding]::ASCII.GetString($Bytes, 0, 8) } else { "" }
	if ($Header -ne "<roblox!") {
		$Context.Response.StatusCode = 400
		$Reply = [Text.Encoding]::UTF8.GetBytes("rejected: not a binary rbxm")
		Write-Output "rejected a request that wasn't a binary rbxm; nothing written"
	} else {
		$FullPath = [System.IO.Path]::GetFullPath($OutPath)
		[System.IO.File]::WriteAllBytes($FullPath, $Bytes)
		$Reply = [Text.Encoding]::UTF8.GetBytes("ok $($Bytes.Length)")
		Write-Output "wrote $($Bytes.Length) bytes to $FullPath"
	}
	$Context.Response.OutputStream.Write($Reply, 0, $Reply.Length)
	$Context.Response.Close()
} finally {
	$Listener.Stop()
}
