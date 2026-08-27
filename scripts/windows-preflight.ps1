# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Check the Windows WSL2 and Docker Desktop prerequisites.

$ErrorActionPreference = 'Stop'

$scriptName  = Split-Path -Leaf $PSCommandPath
$scriptRc    = 0
$scriptError = $null
$debugOn     = $env:DEBUG -eq '1'

if ($debugOn) {
    Write-Host "[Debug] [>> Entering $scriptName]"
}

try {
    Write-Host '[Info] Ubuntu Kernel Debug Lab Windows host preflight'

    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host ("[Info] Windows [{0}] Version [{1}]" -f $os.Caption, $os.Version)

    # Lab commands run from Ubuntu WSL2, so Windows must provide wsl.exe.
    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        throw 'WSL is not available. Install it from elevated PowerShell with [wsl --install]'
    }

    $null = wsl.exe --version 2>&1
    # Finding wsl.exe is not enough. Also check that WSL answers.
    if ($LASTEXITCODE -ne 0) {
        throw 'WSL is installed but [wsl --version] did not complete successfully'
    }
    Write-Host '[Info] WSL [installed]'

    Write-Host '[Info] WSL distributions [listing follows]'
    wsl.exe -l -v
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to list WSL distributions with [wsl -l -v]'
    }

    # Both the Docker CLI and Linux daemon are required before the WSL lab can run.
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw 'Docker CLI is unavailable. Install or start Docker Desktop'
    }

    $dockerVersion = docker version --format '{{.Client.Version}}' 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'Docker Desktop is not running or the Docker daemon is unavailable'
    }

    $dockerOs = docker info --format '{{.OSType}}' 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to query Docker Desktop'
    }

    Write-Host ("[Info] Docker client [{0}]" -f $dockerVersion)
    Write-Host ("[Info] Docker OS [{0}]" -f $dockerOs)

    # The controller image uses Linux. Windows container mode is not supported.
    if ($dockerOs -ne 'linux') {
        throw "Docker OS [$dockerOs] is not supported. Expected [linux]"
    }

    Write-Host '[Info] Windows-side checks [PASS]'
    Write-Host '[Info] Run the lab from an Ubuntu WSL2 terminal'
    Write-Host '[Info] Next command [make preflight]'
}
catch {
    $scriptRc    = 1
    $scriptError = $_.Exception.Message
}
finally {
    if ($debugOn) {
        Write-Host "[Debug] [<< Exiting $scriptName] [rc=$scriptRc]"
    }
}

if ($scriptRc -ne 0) {
    Write-Error "[Error] $scriptError"
    exit $scriptRc
}
