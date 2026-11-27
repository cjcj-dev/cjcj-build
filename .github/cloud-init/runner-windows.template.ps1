$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  # Stock Server 2025 has none of the developer tools on windows-2025 hosted images.
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Set-ExecutionPolicy Bypass -Scope Process -Force
  Invoke-Expression ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
  $choco = Join-Path $env:ProgramData 'chocolatey\bin\choco.exe'
  & $choco install git powershell-core nodejs-lts gh maven -y --no-progress
  if ($LASTEXITCODE -notin @(0,3010)) { throw "Runner tools install: $LASTEXITCODE" }
  $env:Path = "C:\Program Files\Git\bin;C:\Program Files\Git\cmd;" + [Environment]::GetEnvironmentVariable('Path','Machine')
  $env:AGENT_TOOLSDIRECTORY = 'C:\hostedtoolcache\windows'
  New-Item -ItemType Directory -Force $env:AGENT_TOOLSDIRECTORY,C:\actions-runner | Out-Null
  Set-Location C:\actions-runner
  Invoke-WebRequest -UseBasicParsing "https://github.com/actions/runner/releases/download/v__RUNNER_VERSION__/actions-runner-win-__ARCH__-__RUNNER_VERSION__.zip" -OutFile runner.zip
  Expand-Archive runner.zip -DestinationPath . -Force
  Remove-Item runner.zip
  $env:HOME = 'C:\actions-runner\home'
  New-Item -ItemType Directory -Force -Path $env:HOME | Out-Null
  & .\run.cmd --jitconfig '__JIT__'
  if ($LASTEXITCODE -ne 0) { throw "Runner exited: $LASTEXITCODE" }
} finally {
  Stop-Computer -Force
}
