# Windows PowerShell: forward the server's PostgreSQL (127.0.0.1:5432 on EC2) to localhost:15432
# through SSM Session Manager (no SSH, no open port). Needs the Session Manager plugin.
#   .\scripts\db-tunnel.ps1 -InstanceId i-0123456789abcdef0 -Region eu-west-3
# Then point DBeaver at host localhost, port 15432. Press Ctrl+C to close the tunnel.
param(
    [Parameter(Mandatory = $true)][string]$InstanceId,
    [string]$Region = "eu-west-3",
    [int]$LocalPort = 15432
)

# Quoting JSON on the PowerShell command line is fragile, so pass it as a file.
$paramsFile = Join-Path $env:TEMP "cloudshop-tunnel.json"
@{ portNumber = @("5432"); localPortNumber = @("$LocalPort") } | ConvertTo-Json -Compress |
    Set-Content -Path $paramsFile -Encoding ascii

Write-Host "Tunnel opening on localhost:$LocalPort (Ctrl+C to close)"
aws ssm start-session --target $InstanceId --region $Region `
    --document-name AWS-StartPortForwardingSession `
    --parameters "file://$paramsFile"
