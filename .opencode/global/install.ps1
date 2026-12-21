$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
$cfg = Join-Path $HOME '.config\opencode'
New-Item -ItemType Directory -Force $cfg | Out-Null

Copy-Item -Recurse -Force (Join-Path $src 'skills\*') (New-Item -ItemType Directory -Force (Join-Path $cfg 'skills'))
Copy-Item -Force (Join-Path $src 'OrchestratorWorkflow.md') $cfg
Copy-Item -Force (Join-Path $src 'CLAUDE.md') $cfg

$agents = (Get-Content (Join-Path $src 'AGENTS.md') -Raw).Replace('{{HOME_CFG}}', $cfg)
Set-Content -Path (Join-Path $cfg 'AGENTS.md') -Value $agents -NoNewline

$configPath = Join-Path $cfg 'opencode.json'
if (Test-Path $configPath) {
    Write-Host "opencode.json exists, not overwritten. Make sure it has the superpowers plugin and these instructions:"
    Write-Host "  $cfg\CLAUDE.md"
    Write-Host "  $cfg\skills\i-have-adhd\SKILL.md"
} else {
    $json = [ordered]@{
        plugins      = @('superpowers@git+https://github.com/obra/superpowers.git')
        instructions = @(
            (Join-Path $cfg 'CLAUDE.md').Replace('\', '/'),
            (Join-Path $cfg 'skills\i-have-adhd\SKILL.md').Replace('\', '/')
        )
    } | ConvertTo-Json -Depth 5
    Set-Content -Path $configPath -Value $json
}
Write-Host "Done. Restart opencode."
