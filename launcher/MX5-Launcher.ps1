# MX-5 Racing launcher and installer. Windows PowerShell 5.1. Keep this file ASCII only.
# No admin rights (the .NET SDK installer asks Windows for permission itself), no registry writes,
# no execution-policy changes, no passwords or tokens handled here.
param(
    [switch]$SelfTest,          # checks the logic with no side effects, then exits
    [string]$Screenshot = ''    # draws the window to this PNG off screen, then exits
)

$ErrorActionPreference = 'Stop'

$RepoUrl = 'https://github.com/skyxiel/mx-5-racing.git'
$ReleasesUrl = 'https://github.com/skyxiel/mx-5-racing/releases'
$DefaultClone = 'C:\Godot Game\mx-5-racing'
$GodotName = 'Godot_v4.8-stable_mono_win64'
$GodotBase = 'https://github.com/godotengine/godot-builds/releases/download/4.8-stable'
$GodotZip = "$GodotName.zip"
$GodotHome = Join-Path $env:USERPROFILE 'Godot'

# ---------------------------------------------------------------- pure logic (covered by -SelfTest)

# Quotes one argument the way Windows programs split a command line.
function ConvertTo-Argument([string]$Text) {
    if ($Text.Length -gt 0 -and $Text -notmatch '[\s"]') { return $Text }
    $t = $Text -replace '(\\*)"', '$1$1\"'
    $t = $t -replace '(\\+)$', '$1$1'
    return '"' + $t + '"'
}

function Join-Arguments([string[]]$List) {
    return (($List | ForEach-Object { ConvertTo-Argument $_ }) -join ' ')
}

function Get-GitVersion([string]$Text) {
    if ($Text -match 'git version (\d+\.\d+\.\d+)') { return $Matches[1] }
    return $null
}

# Newest 10.x SDK in the output of "dotnet --list-sdks".
function Get-Sdk10([string]$Text) {
    $found = @([regex]::Matches($Text, '(?m)^(10\.\d+\.\d+)') | ForEach-Object { $_.Groups[1].Value })
    if ($found.Count -eq 0) { return $null }
    return ($found | Sort-Object { [version]$_ } | Select-Object -Last 1)
}

# The SHA-512 listed for one file name in SHA512-SUMS.txt.
function Get-SumFor([string]$Text, [string]$FileName) {
    foreach ($line in ($Text -split "`n")) {
        if ($line.Trim() -match '^([0-9a-fA-F]{128})\s+\*?(.+)$' -and $Matches[2] -ceq $FileName) {
            return $Matches[1].ToLower()
        }
    }
    return $null
}

function Test-Stale([datetime]$NewestSource, $BuildTime) {
    if ($null -eq $BuildTime) { return $true }
    return ($NewestSource -gt $BuildTime)
}

# The Steam build of Godot cannot run C#.
function Test-SteamPath([string]$Path) { return ($Path -match '[\\/]steamapps[\\/]') }

# ---------------------------------------------------------------- settings and detection

function Test-RepoRoot([string]$Path) {
    if (-not $Path) { return $false }
    return ((Test-Path -LiteralPath (Join-Path $Path 'project.godot')) -and
            (Test-Path -LiteralPath (Join-Path $Path 'Mx5Racing.csproj')))
}

function Read-Settings {
    $s = @{ godotPath = ''; repoPath = '' }
    if (Test-Path -LiteralPath $script:SettingsFile) {
        try {
            $j = Get-Content -LiteralPath $script:SettingsFile -Raw | ConvertFrom-Json
            if ($j.godotPath) { $s.godotPath = [string]$j.godotPath }
            if ($j.repoPath) { $s.repoPath = [string]$j.repoPath }
        } catch { }
    }
    return $s
}

function Save-Settings {
    $script:Settings | ConvertTo-Json | Set-Content -LiteralPath $script:SettingsFile -Encoding UTF8
}

function Find-Repo {
    $parent = Split-Path -Parent $PSScriptRoot
    foreach ($p in @($parent, $script:Settings.repoPath, $DefaultClone)) {
        if ($p -and (Test-RepoRoot $p)) { return $p }
    }
    return $null
}

# Picks up tools installed since this window opened.
function Update-PathVariable {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Find-Tool([string]$Name, [string[]]$Fallbacks) {
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    foreach ($f in $Fallbacks) { if (Test-Path -LiteralPath $f) { return $f } }
    return $null
}

function Find-Git {
    return Find-Tool 'git.exe' @("$env:ProgramFiles\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")
}

function Find-Dotnet { return Find-Tool 'dotnet.exe' @("$env:ProgramFiles\dotnet\dotnet.exe") }

# Short command whose output we need straight away.
function Invoke-Quick([string]$File, [string[]]$Arguments, [string]$Folder) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $File
    $psi.Arguments = Join-Arguments $Arguments
    if ($Folder) { $psi.WorkingDirectory = $Folder }
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    try {
        $p = [System.Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(20000)) { $p.Kill(); return @{ Code = -1; Out = 'timed out' } }
        return @{ Code = $p.ExitCode; Out = ($out.Result + $err.Result) }
    } catch {
        return @{ Code = -1; Out = $_.Exception.Message }
    }
}

# A usable Godot is the 4.8 .NET build (GodotSharp folder beside it) that is not Steam's.
function Test-GodotExe([string]$Path) {
    if (-not $Path -or (Test-SteamPath $Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if (-not (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $Path) 'GodotSharp'))) { return $false }
    $v = [string](Get-Item -LiteralPath $Path).VersionInfo.ProductVersion
    return ($v -match '^4\.8\..*mono')
}

function Find-Godot {
    $default = Join-Path (Join-Path $GodotHome $GodotName) "$GodotName.exe"
    foreach ($p in @($default, $script:Settings.godotPath)) { if (Test-GodotExe $p) { return $p } }
    return $null
}

function Get-ConsoleGodot {
    $c = $script:State.Godot -replace '\.exe$', '_console.exe'
    if (Test-Path -LiteralPath $c) { return $c }
    return $script:State.Godot
}

function Get-FileTime([string]$Path) {
    if (Test-Path -LiteralPath $Path) { return (Get-Item -LiteralPath $Path -Force).LastWriteTime }
    return $null
}

function Get-NewestTime($Files) {
    $newest = [datetime]::MinValue
    foreach ($f in $Files) { if ($f.LastWriteTime -gt $newest) { $newest = $f.LastWriteTime } }
    return $newest
}

function Get-BuildInfo([string]$Repo) {
    $files = @(Get-ChildItem -LiteralPath $Repo -File -Filter '*.csproj')
    foreach ($dir in 'godot', 'sim') {
        $d = Join-Path $Repo $dir
        if (Test-Path -LiteralPath $d) {
            $files += @(Get-ChildItem -LiteralPath $d -Recurse -File |
                Where-Object { $_.Extension -in '.cs', '.csproj' -and $_.FullName -notmatch '\\(bin|obj)\\' })
        }
    }
    $time = $null
    $dll = Join-Path $Repo '.godot\mono\temp\bin\Debug\Mx5Racing.dll'
    if (Test-Path -LiteralPath $dll) {
        $time = Get-FileTime $dll
        $stamp = Get-FileTime (Join-Path $Repo '.godot\launcher_build.stamp')
        if ($stamp -and $stamp -gt $time) { $time = $stamp }
    }
    $stale = (Test-Stale (Get-NewestTime $files) $time) -or
             (Test-Path -LiteralPath (Join-Path $Repo '.godot\launcher_rebuild'))
    return @{ Time = $time; Stale = $stale }
}

# Godot must import new art before the game can load it; running from source does not do that.
function Test-ImportNeeded([string]$Repo) {
    if (-not (Test-Path -LiteralPath (Join-Path $Repo '.godot\imported'))) { return $true }
    $time = $null
    foreach ($n in '.godot\launcher_import.stamp', '.godot\uid_cache.bin') {
        $t = Get-FileTime (Join-Path $Repo $n)
        if ($t -and ($null -eq $time -or $t -gt $time)) { $time = $t }
    }
    $assets = Get-ChildItem -LiteralPath (Join-Path $Repo 'godot') -Recurse -File |
        Where-Object { $_.Extension -notin '.cs', '.uid', '.import' }
    return (Test-Stale (Get-NewestTime $assets) $time)
}

function Set-Stamp([string]$Name) {
    $dir = Join-Path $script:Repo '.godot'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    Set-Content -LiteralPath (Join-Path $dir $Name) -Value (Get-Date -Format o) -Encoding ASCII
}

function Get-Version {
    if ($script:Repo) {
        $f = Join-Path $script:Repo 'VERSION'
        if (Test-Path -LiteralPath $f) { return ([string](Get-Content -LiteralPath $f -TotalCount 1)).Trim() }
    }
    return ''
}

# ---------------------------------------------------------------- self test

function Invoke-SelfTest {
    $script:Failed = 0
    function Check([string]$Name, $Actual, $Expected) {
        if ([string]$Actual -ceq [string]$Expected) { Write-Output "PASS $Name" }
        else { Write-Output "FAIL $Name : got '$Actual' expected '$Expected'"; $script:Failed++ }
    }
    Check 'git version' (Get-GitVersion 'git version 2.56.1.windows.2') '2.56.1'
    Check 'git missing' (Get-GitVersion 'not recognised') ''
    Check 'sdk 10 newest' (Get-Sdk10 "8.0.400 [x]`r`n10.0.100 [x]`r`n10.0.300 [x]`r`n") '10.0.300'
    Check 'sdk 10 absent' (Get-Sdk10 "8.0.400 [x]`r`n9.0.100 [x]") ''
    $a = 'a' * 128; $b = 'b' * 128
    $sums = "$a  Godot_v4.8-stable_mono_win64.exe.debugsymbols.zip`n$b  $GodotZip`n"
    Check 'sum for exact name' (Get-SumFor $sums $GodotZip) $b
    Check 'sum absent' (Get-SumFor $sums 'other.zip') ''
    Check 'zip url' "$GodotBase/$GodotZip" 'https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_mono_win64.zip'
    Check 'plain argument' (ConvertTo-Argument '--path') '--path'
    Check 'path with spaces' (ConvertTo-Argument 'C:\Godot Game\mx-5-racing') '"C:\Godot Game\mx-5-racing"'
    Check 'trailing backslash' (ConvertTo-Argument 'C:\Godot Game\') '"C:\Godot Game\\"'
    Check 'embedded quote' (ConvertTo-Argument 'a "b"') '"a \"b\""'
    Check 'empty argument' (ConvertTo-Argument '') '""'
    Check 'argument list' (Join-Arguments @('--path', 'C:\a b', '--import')) '--path "C:\a b" --import'
    # Round trip through a real child process (read only).
    $r = Invoke-Quick "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
        @('-NoProfile', '-Command', "Write-Output 'C:\Godot Game\x'") $null
    Check 'quoting survives a child process' $r.Out.Trim() 'C:\Godot Game\x'
    $now = Get-Date
    Check 'never built' (Test-Stale $now $null) 'True'
    Check 'source newer' (Test-Stale $now $now.AddMinutes(-1)) 'True'
    Check 'build newer' (Test-Stale $now $now.AddMinutes(1)) 'False'
    Check 'steam path refused' (Test-GodotExe 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.exe') 'False'
    Check 'missing exe refused' (Test-GodotExe 'C:\nowhere\godot.exe') 'False'
    Write-Output "Detected: git=$(Find-Git) dotnet=$(Find-Dotnet) godot=$(Find-Godot) repo=$script:Repo"
    if ($script:Repo) {
        $bi = Get-BuildInfo $script:Repo
        Write-Output "Build: time=$($bi.Time) stale=$($bi.Stale) import=$(Test-ImportNeeded $script:Repo) version=$(Get-Version)"
    }
    Write-Output "$script:Failed failure(s)"
}

# ---------------------------------------------------------------- start up

$script:SettingsFile = Join-Path $PSScriptRoot 'launcher.local.json'
$script:Settings = Read-Settings
$script:Repo = Find-Repo

if ($SelfTest) {
    Invoke-SelfTest
    exit $script:Failed
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Mx5 -Name Native -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
[void][Mx5.Native]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()

# Child processes: never wait for hidden console input, never leave build servers holding our pipes.
$env:GIT_TERMINAL_PROMPT = '0'
$env:MSBUILDDISABLENODEREUSE = '1'
$env:DOTNET_CLI_UI_LANGUAGE = 'en'

# ---------------------------------------------------------------- window

function New-Control([string]$Type, [int]$X, [int]$Y, [int]$W, [int]$H, [string]$Text) {
    $c = New-Object "System.Windows.Forms.$Type"
    $c.SetBounds($X, $Y, $W, $H)
    if ($Text) { $c.Text = $Text }
    $script:Form.Controls.Add($c)
    return $c
}

$script:Form = New-Object System.Windows.Forms.Form
$Form = $script:Form
$Form.SuspendLayout()
$Form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$Form.AutoScaleMode = 'Dpi'
$Form.Text = 'MX-5 Racing, alpha'
$Form.ClientSize = New-Object System.Drawing.Size(560, 530)
$Form.FormBorderStyle = 'FixedSingle'
$Form.MaximizeBox = $false
$Form.StartPosition = 'CenterScreen'
$Form.BackColor = [System.Drawing.Color]::White
$Form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$title = New-Control Label 16 12 300 30 'MX-5 Racing'
$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
$script:VersionLabel = New-Control Label 320 22 224 20 ''
$VersionLabel.TextAlign = 'TopRight'
$VersionLabel.ForeColor = [System.Drawing.Color]::DimGray

$script:Rows = @{}
$y = 56
foreach ($row in @(@('Git', 'Git'), @('Dotnet', '.NET SDK 10'), @('Godot', 'Godot 4.8 .NET'),
                   @('Files', 'Game files'), @('Build', 'Last build'))) {
    [void](New-Control Label 16 $y 110 20 $row[1])
    $value = New-Control Label 130 $y 320 20 'Checking...'
    $value.AutoEllipsis = $true
    $Rows[$row[0]] = $value
    $y += 24
}
$script:GodotLink = New-Control LinkLabel 456 104 90 20 'Choose...'
$GodotLink.TextAlign = 'TopRight'

$script:Buttons = @{}
$specs = @(
    @('Play', 16, 188, 170, 40, 'Play'),
    @('Update', 195, 188, 170, 40, 'Update'),
    @('Install', 374, 188, 170, 40, 'Install missing parts'),
    @('Editor', 16, 236, 170, 30, 'Open editor'),
    @('Shortcut', 195, 236, 170, 30, 'Create desktop shortcut'),
    @('Notes', 374, 236, 170, 30, 'Release notes')
)
foreach ($s in $specs) {
    $b = New-Control Button $s[1] $s[2] $s[3] $s[4] $s[5]
    $b.FlatStyle = 'System'
    $Buttons[$s[0]] = $b
}
$Buttons.Play.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11)

$script:StatusLabel = New-Control Label 16 278 528 20 'Ready.'
$script:LogBox = New-Control TextBox 16 302 528 212 ''
$LogBox.Multiline = $true
$LogBox.ReadOnly = $true
$LogBox.ScrollBars = 'Vertical'
$LogBox.BackColor = [System.Drawing.Color]::FromArgb(246, 246, 246)
$LogBox.Font = New-Object System.Drawing.Font('Consolas', 8.5)
$Form.ResumeLayout($false)
$Form.PerformLayout()

function Write-Log([string]$Line) {
    if ($LogBox.TextLength -gt 200000) { $LogBox.Text = $LogBox.Text.Substring(100000) }
    $LogBox.AppendText($Line + "`r`n")
}

function Show-Message([string]$Text, [string]$Icon = 'Information') {
    [void][System.Windows.Forms.MessageBox]::Show($Form, $Text, 'MX-5 Racing', 'OK', $Icon)
}

function Confirm-Action([string]$Text) {
    return ([System.Windows.Forms.MessageBox]::Show($Form, $Text, 'MX-5 Racing', 'OKCancel', 'Question') -eq 'OK')
}

function Set-Row([string]$Key, [bool]$Ok, [string]$Detail) {
    if ($Ok) { $Rows[$Key].Text = "OK - $Detail"; $Rows[$Key].ForeColor = [System.Drawing.Color]::DarkGreen }
    else { $Rows[$Key].Text = $Detail; $Rows[$Key].ForeColor = [System.Drawing.Color]::Firebrick }
}

function Update-Status {
    Update-PathVariable
    $st = @{ Git = Find-Git; Dotnet = Find-Dotnet; Sdk = $null; Godot = Find-Godot }
    $script:State = $st

    $v = $null
    if ($st.Git) { $v = Get-GitVersion (Invoke-Quick $st.Git @('--version') $null).Out }
    if ($v) { Set-Row Git $true $v } else { $st.Git = $null; Set-Row Git $false 'Missing - Git is not installed' }

    if ($st.Dotnet) { $st.Sdk = Get-Sdk10 (Invoke-Quick $st.Dotnet @('--list-sdks') $null).Out }
    if ($st.Sdk) { Set-Row Dotnet $true $st.Sdk } else { Set-Row Dotnet $false 'Missing - no .NET 10 SDK found' }

    if ($st.Godot) { Set-Row Godot $true $st.Godot } else { Set-Row Godot $false 'Missing - 4.8 .NET build not found' }

    if ($script:Repo -and -not (Test-RepoRoot $script:Repo)) { $script:Repo = $null }
    if ($script:Repo) {
        $head = ''
        if ($st.Git) {
            $r = Invoke-Quick $st.Git @('-C', $script:Repo, 'log', '-1', '--format=%h') $null
            if ($r.Code -eq 0) { $head = "commit $($r.Out.Trim()), " }
        }
        Set-Row Files $true "$head$script:Repo"
        $b = Get-BuildInfo $script:Repo
        if ($null -eq $b.Time) { Set-Row Build $false 'Not built yet - Play will build' }
        elseif ($b.Stale) { Set-Row Build $false 'Out of date - Play will rebuild' }
        else { Set-Row Build $true $b.Time.ToString('d MMM yyyy HH:mm') }
    } else {
        Set-Row Files $false 'Not on this PC yet'
        Set-Row Build $false 'Nothing to build yet'
    }

    $version = Get-Version
    if ($version) { $VersionLabel.Text = "version $version" } else { $VersionLabel.Text = 'version unknown' }
    Set-Buttons
}

function Set-Buttons {
    $idle = -not $script:Busy
    $st = $script:State
    $ready = $idle -and $script:Repo -and $st.Sdk -and $st.Godot
    $Buttons.Play.Enabled = [bool]$ready
    $Buttons.Editor.Enabled = [bool]$ready
    $Buttons.Update.Enabled = [bool]($idle -and $script:Repo -and $st.Git)
    $Buttons.Shortcut.Enabled = [bool]($idle -and $script:Repo)
    $Buttons.Install.Enabled = [bool]($idle -and -not ($st.Git -and $st.Sdk -and $st.Godot -and $script:Repo))
    if ($script:Repo) { $Buttons.Install.Text = 'Install missing parts' } else { $Buttons.Install.Text = 'Set up on this PC' }
    $GodotLink.Enabled = $idle
}

# ---------------------------------------------------------------- long jobs
# A job is a list of steps run one after another. A step either starts a program (File, Args), whose
# output is read by a timer so the window stays responsive, or runs a script block (Action).

$script:Busy = $false
$script:Steps = New-Object System.Collections.Queue
$script:Run = $null

function Start-Job2([object[]]$StepList) {
    $script:Steps.Clear()
    foreach ($s in $StepList) { $script:Steps.Enqueue($s) }
    $script:Busy = $true
    Set-Buttons
    Start-NextStep
}

function Stop-JobList([string]$Message) {
    $script:Steps.Clear()
    $script:Run = $null
    $script:Busy = $false
    $Timer.Stop()
    $StatusLabel.Text = 'Stopped.'
    Write-Log "STOPPED: $Message"
    Update-Status
    Show-Message $Message 'Warning'
}

function Start-NextStep {
    try {
        while ($script:Steps.Count -gt 0) {
            $step = $script:Steps.Dequeue()
            $StatusLabel.Text = "$($step.Title)..."
            Write-Log "== $($step.Title)"
            if ($step.Action) { & $step.Action; continue }

            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $step.File
            $psi.Arguments = Join-Arguments $step.Args
            if ($step.Folder) { $psi.WorkingDirectory = $step.Folder }
            $psi.UseShellExecute = $false
            $psi.CreateNoWindow = $true
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true
            $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
            $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
            $p = [System.Diagnostics.Process]::Start($psi)
            $script:Run = @{
                Step = $step; Process = $p; ExitedAt = $null
                Tail = New-Object System.Collections.Generic.List[string]
                Streams = @(
                    @{ Reader = $p.StandardOutput; Task = $p.StandardOutput.ReadLineAsync() },
                    @{ Reader = $p.StandardError; Task = $p.StandardError.ReadLineAsync() })
            }
            $Timer.Start()
            return
        }
        $script:Busy = $false
        $Timer.Stop()
        $StatusLabel.Text = 'Done.'
        Update-Status
    } catch {
        Stop-JobList $_.Exception.Message
    }
}

function Get-PlainError([string]$Title, [string]$Output, [int]$Code) {
    $hint = switch -Regex ($Output) {
        'being used by another process|cannot access the file' { 'A file is in use. Close the game and the Godot editor, then try again.'; break }
        'Authentication failed|could not read Username|Repository not found|terminal prompts disabled' {
            'GitHub did not let this PC in. Try again and sign in, in the browser window, with the account that owns the game.'; break }
        'Could not resolve host|unable to access|NU1301|Unable to load the service index|Failed to connect' {
            'The internet (or the server) could not be reached. Check the connection and try again.'; break }
        'No space left|not enough space' { 'The disk is full.'; break }
        'Not possible to fast-forward|divergent|have diverged' {
            'This PC has commits that GitHub does not, so it cannot simply update. Nothing was changed.'; break }
        'would be overwritten' { 'New files from GitHub would overwrite files on this PC. Nothing was changed; move those files (listed in the log) first.'; break }
        'error CS\d+' { 'The game code did not compile. The first "error CS" line in the log says where.'; break }
        default { 'The log box shows what the program said.' }
    }
    return "$Title failed (code $Code).`r`n`r`n$hint"
}

$script:Timer = New-Object System.Windows.Forms.Timer
$Timer.Interval = 100
$Timer.Add_Tick({
    $run = $script:Run
    if ($null -eq $run) { return }
    try {
        $open = 0
        foreach ($s in $run.Streams) {
            $n = 0
            while ($s.Task -and $s.Task.IsCompleted -and $n -lt 200) {
                $line = $s.Task.Result
                if ($null -eq $line) { $s.Task = $null; break }
                # Drop colour codes; winget and Godot also draw progress that is noise here.
                $line = $line -replace '\x1b\[[0-9;]*m', ''
                if ($line.Trim() -and $line -notmatch '^\s*\[\s*(\d+%|DONE)\s*\]' -and $line -notmatch '[\u2580-\u259F]|^\s*[-\\|/]\s*$') {
                    Write-Log $line
                    $run.Tail.Add($line)
                }
                $s.Task = $s.Reader.ReadLineAsync()
                $n++
            }
            if ($s.Task) { $open++ }
        }
        if ($run.Step.Progress -and (Test-Path -LiteralPath $run.Step.Progress)) {
            $mb = [math]::Round((Get-Item -LiteralPath $run.Step.Progress).Length / 1MB)
            $StatusLabel.Text = "$($run.Step.Title)... $mb MB"
        }
        if (-not $run.Process.HasExited) { return }
        # A helper left running can hold the output open, so do not wait for it for ever.
        if ($null -eq $run.ExitedAt) { $run.ExitedAt = Get-Date }
        if ($open -gt 0 -and ((Get-Date) - $run.ExitedAt).TotalSeconds -lt 2) { return }
        $Timer.Stop()
        $script:Run = $null
        $code = $run.Process.ExitCode
        if ($code -ne 0 -and -not $run.Step.IgnoreExit) {
            Stop-JobList (Get-PlainError $run.Step.Title ($run.Tail -join "`n") $code)
            return
        }
        if ($run.Step.OnOk) { & $run.Step.OnOk }
        Start-NextStep
    } catch {
        Stop-JobList $_.Exception.Message
    }
})

# ---------------------------------------------------------------- actions

function Get-BuildSteps {
    $steps = @()
    if ((Get-BuildInfo $script:Repo).Stale) {
        $steps += @{ Title = 'Building the game'; File = $State.Dotnet; Folder = $script:Repo
            Args = @('build', (Join-Path $script:Repo 'Mx5Racing.csproj'), '-nologo', '-v', 'minimal', '-nodeReuse:false', '-p:UseSharedCompilation=false')
            OnOk = {
                Set-Stamp 'launcher_build.stamp'
                Remove-Item -LiteralPath (Join-Path $script:Repo '.godot\launcher_rebuild') -ErrorAction SilentlyContinue
            } }
    }
    if (Test-ImportNeeded $script:Repo) {
        $steps += @{ Title = 'Importing game art (slow the first time)'; File = (Get-ConsoleGodot)
            Args = @('--headless', '--path', $script:Repo, '--import')
            OnOk = { Set-Stamp 'launcher_import.stamp' } }
    }
    return $steps
}

function Start-Godot([string[]]$Arguments) {
    Start-Process -FilePath $State.Godot -ArgumentList (Join-Arguments $Arguments) -WorkingDirectory $script:Repo
}

function Invoke-Play {
    Start-Job2 (@(Get-BuildSteps) + @{ Title = 'Starting the game'; Action = { Start-Godot @('--path', $script:Repo) } })
}

function Invoke-Editor {
    Start-Job2 (@(Get-BuildSteps) + @{ Title = 'Opening the editor'; Action = { Start-Godot @('--editor', '--path', $script:Repo) } })
}

function Invoke-Update {
    $r = Invoke-Quick $State.Git @('-C', $script:Repo, 'status', '--porcelain', '--untracked-files=no') $null
    if ($r.Code -ne 0) { Show-Message "Git could not read the game folder:`r`n`r`n$($r.Out)" 'Warning'; return }
    if ($r.Out.Trim()) {
        Write-Log 'Changed files on this PC:'
        Write-Log $r.Out.TrimEnd()
        Show-Message ("Not updated: this PC has changes that are not saved to Git yet (listed in the log box).`r`n`r`n" +
            "Nothing has been touched. Commit them, or ask Claude to, and then press Update again.")
        return
    }
    $script:HeadBefore = (Invoke-Quick $State.Git @('-C', $script:Repo, 'rev-parse', 'HEAD') $null).Out.Trim()
    Start-Job2 @(@{ Title = 'Updating from GitHub'; File = $State.Git; Args = @('-C', $script:Repo, 'pull', '--ff-only')
        OnOk = {
            $after = (Invoke-Quick $State.Git @('-C', $script:Repo, 'rev-parse', 'HEAD') $null).Out.Trim()
            if ($after -eq $script:HeadBefore) { Write-Log 'Already up to date.' }
            else {
                Set-Stamp 'launcher_rebuild'
                Write-Log 'Updated. Play will rebuild. If the launcher itself changed, close and reopen it.'
            }
        } })
}

function Show-FolderDialog {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Where should the game go?'
    $d.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
    $d.AutoScaleMode = 'Dpi'
    $d.ClientSize = New-Object System.Drawing.Size(460, 90)
    $d.FormBorderStyle = 'FixedDialog'
    $d.StartPosition = 'CenterParent'
    $d.MaximizeBox = $false
    $d.MinimizeBox = $false
    $box = New-Object System.Windows.Forms.TextBox
    $box.SetBounds(12, 14, 350, 24); $box.Text = $DefaultClone
    $browse = New-Object System.Windows.Forms.Button
    $browse.SetBounds(370, 12, 78, 26); $browse.Text = 'Browse...'
    $script:FolderBox = $box
    $browse.Add_Click({
        $f = New-Object System.Windows.Forms.FolderBrowserDialog
        $f.Description = 'Pick a folder. The game goes into an mx-5-racing folder inside it.'
        if ($f.ShowDialog() -eq 'OK') { $script:FolderBox.Text = Join-Path $f.SelectedPath 'mx-5-racing' }
    })
    $ok = New-Object System.Windows.Forms.Button
    $ok.SetBounds(284, 52, 78, 26); $ok.Text = 'OK'; $ok.DialogResult = 'OK'
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.SetBounds(370, 52, 78, 26); $cancel.Text = 'Cancel'; $cancel.DialogResult = 'Cancel'
    $d.Controls.AddRange(@($box, $browse, $ok, $cancel))
    $d.AcceptButton = $ok
    $d.CancelButton = $cancel
    $result = $d.ShowDialog($Form)
    $text = $box.Text.Trim()
    $d.Dispose()
    if ($result -eq 'OK' -and $text) { return $text }
    return $null
}

function Get-WingetSteps([string]$Winget, [string]$Name, [string]$Id, [string[]]$Extra) {
    return @{ Title = "Installing $Name"; File = $Winget; IgnoreExit = $true
        Args = @('install', '--id', $Id, '-e', '--source', 'winget', '--accept-package-agreements',
                 '--accept-source-agreements', '--disable-interactivity') + $Extra }
}

function Get-GodotSteps {
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (-not (Test-Path -LiteralPath $GodotHome)) { New-Item -ItemType Directory -Path $GodotHome | Out-Null }
    # A new empty folder for the download, inside the Godot folder.
    $script:Temp = Join-Path $GodotHome ('download-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $script:Temp | Out-Null
    $zip = Join-Path $script:Temp $GodotZip
    $sums = Join-Path $script:Temp 'SHA512-SUMS.txt'
    $unpack = Join-Path $script:Temp 'unpacked'
    New-Item -ItemType Directory -Path $unpack | Out-Null
    return @(
        @{ Title = 'Downloading the checksum list'; File = $curl; Args = @('-sS', '-L', '--fail', '-o', $sums, "$GodotBase/SHA512-SUMS.txt") },
        @{ Title = 'Downloading Godot'; File = $curl; Progress = $zip; Args = @('-sS', '-L', '--fail', '-o', $zip, "$GodotBase/$GodotZip") },
        @{ Title = 'Checking the download'; Action = {
            $want = Get-SumFor (Get-Content -LiteralPath (Join-Path $script:Temp 'SHA512-SUMS.txt') -Raw) $GodotZip
            $have = (Get-FileHash -LiteralPath (Join-Path $script:Temp $GodotZip) -Algorithm SHA512).Hash.ToLower()
            if (-not $want -or $want -ne $have) {
                throw "The Godot download does not match its published checksum, so it was not unpacked. It is in $script:Temp. Try again."
            }
            Write-Log 'SHA-512 matches the release.'
        } },
        @{ Title = 'Unpacking Godot'; File = $tar; Args = @('-xf', $zip, '-C', $unpack) },
        @{ Title = 'Putting Godot in place'; Action = {
            $target = Join-Path $GodotHome $GodotName
            if (Test-Path -LiteralPath $target) {
                throw "The folder $target already exists but does not hold a working Godot. Rename it, then try again."
            }
            Move-Item -LiteralPath (Join-Path (Join-Path $script:Temp 'unpacked') $GodotName) -Destination $target
            Remove-Item -LiteralPath $script:Temp -Recurse -Force
        } }
    )
}

function Set-ClonedRepo([string]$Path) {
    $script:Repo = $Path
    $script:Settings.repoPath = $Path
    Save-Settings
    Write-Log "Game files are in $Path"
}

function Invoke-Install {
    $lines = @()
    $needWinget = (-not $State.Git) -or (-not $State.Sdk)
    $winget = Find-Tool 'winget.exe' @("$env:LOCALAPPDATA\Microsoft\WindowsApps\winget.exe")
    if ($needWinget -and -not $winget) {
        Show-Message ("Windows Package Manager (winget) is missing, so Git and .NET cannot be installed from here.`r`n`r`n" +
            "Install 'App Installer' from the Microsoft Store, then try again.") 'Warning'
        return
    }
    if (-not $State.Git) { $lines += '- Git (Git.Git), from github.com/git-for-windows through winget, about 72 MB' }
    if (-not $State.Sdk) { $lines += '- .NET SDK 10 (Microsoft.DotNet.SDK.10), from Microsoft through winget, about 210 MB. Windows will ask permission.' }
    if (-not $State.Godot) { $lines += "- Godot 4.8 .NET ($GodotZip), from github.com/godotengine/godot-builds, about 100 MB, into $GodotHome" }
    if (-not $script:Repo) { $lines += "- The game, from $RepoUrl (private: your browser will ask you to sign in to GitHub)" }
    $text = "This will download and install:`r`n`r`n" + ($lines -join "`r`n`r`n")
    if ($needWinget) { $text += "`r`n`r`nPressing OK also accepts the licence terms of the winget packages." }
    if (-not (Confirm-Action "$text`r`n`r`nContinue?")) { return }

    $script:CloneTarget = $null
    if (-not $script:Repo) {
        $target = Show-FolderDialog
        if (-not $target) { return }
        if (Test-RepoRoot $target) { Set-ClonedRepo $target }
        elseif ((Test-Path -LiteralPath $target) -and (Get-ChildItem -LiteralPath $target -Force | Select-Object -First 1)) {
            Show-Message "$target is not empty and does not hold the game. Pick an empty or new folder." 'Warning'
            return
        } else { $script:CloneTarget = $target }
    }

    $steps = @()
    if (-not $State.Git) { $steps += Get-WingetSteps $winget 'Git' 'Git.Git' @('--scope', 'user') }
    if (-not $State.Sdk) { $steps += Get-WingetSteps $winget '.NET SDK 10' 'Microsoft.DotNet.SDK.10' @() }
    if (-not $State.Godot) { $steps += @(Get-GodotSteps) }
    $steps += @{ Title = 'Checking what is installed'; Action = {
        Update-Status
        Set-Buttons
        $missing = @()
        if (-not $State.Git) { $missing += 'Git' }
        if (-not $State.Sdk) { $missing += '.NET SDK 10' }
        if (-not $State.Godot) { $missing += 'Godot 4.8 .NET' }
        if ($missing) { throw "Still missing: $($missing -join ', '). The log box shows why. You can try again." }
        if ($script:CloneTarget) {
            # Git's own credential manager opens a browser window for the sign-in; nothing is typed here.
            $clone = @{ Title = 'Getting the game from GitHub (sign in if a window opens)'; File = $State.Git
                Args = @('clone', '--progress', $RepoUrl, $script:CloneTarget)
                OnOk = {
                    if (-not (Test-RepoRoot $script:CloneTarget)) { throw 'The download finished but the game files are not there.' }
                    Set-ClonedRepo $script:CloneTarget
                } }
            $script:Steps.Enqueue($clone)
        }
    } }
    Start-Job2 $steps
}

function Invoke-ChooseGodot {
    $f = New-Object System.Windows.Forms.OpenFileDialog
    $f.Title = 'Pick the Godot 4.8 .NET program'
    $f.Filter = 'Godot (Godot*.exe)|Godot*.exe'
    if ($f.ShowDialog($Form) -ne 'OK') { return }
    $path = $f.FileName -replace '_console\.exe$', '.exe'
    if (-not (Test-GodotExe $path)) {
        Show-Message ("That is not a usable Godot. It must be the 4.8 .NET (mono) build with its GodotSharp folder beside it.`r`n`r`n" +
            "The Steam version cannot run this game.") 'Warning'
        return
    }
    $script:Settings.godotPath = $path
    Save-Settings
    $default = Join-Path (Join-Path $GodotHome $GodotName) "$GodotName.exe"
    if ((Test-GodotExe $default) -and $path -ne $default) { Show-Message "Saved, but the copy in $GodotHome is used first." }
    Update-Status
}

function Invoke-Shortcut {
    $script1 = Join-Path $script:Repo 'launcher\MX5-Launcher.ps1'
    if (-not (Test-Path -LiteralPath $script1)) { $script1 = $PSCommandPath }
    $link = Join-Path ([Environment]::GetFolderPath('Desktop')) 'MX-5 Racing.lnk'
    if ((Test-Path -LiteralPath $link) -and -not (Confirm-Action 'A desktop shortcut called MX-5 Racing already exists. Replace it?')) { return }
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($link)
    $s.TargetPath = Join-Path $env:SystemRoot 'System32\conhost.exe'
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $s.Arguments = '--headless ' + (Join-Arguments @($ps, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', $script1))
    $s.WorkingDirectory = Split-Path -Parent $script1
    if ($State.Godot) { $s.IconLocation = "$($State.Godot),0" }
    $s.Description = 'MX-5 Racing launcher'
    $s.Save()
    Write-Log "Shortcut created: $link"
}

function Invoke-Safe([scriptblock]$Block) {
    try { & $Block }
    catch {
        Write-Log "ERROR: $($_.Exception.Message)"
        Show-Message $_.Exception.Message 'Warning'
    }
}

$Buttons.Play.Add_Click({ Invoke-Safe { Invoke-Play } })
$Buttons.Editor.Add_Click({ Invoke-Safe { Invoke-Editor } })
$Buttons.Update.Add_Click({ Invoke-Safe { Invoke-Update } })
$Buttons.Install.Add_Click({ Invoke-Safe { Invoke-Install } })
$Buttons.Shortcut.Add_Click({ Invoke-Safe { Invoke-Shortcut } })
$Buttons.Notes.Add_Click({ Invoke-Safe { Start-Process $ReleasesUrl } })
$GodotLink.Add_LinkClicked({ Invoke-Safe { Invoke-ChooseGodot } })

$Form.Add_FormClosing({
    param($formSender, $e)
    if (-not $script:Busy) { return }
    if (-not (Confirm-Action 'Something is still running. Stop it and close?')) { $e.Cancel = $true; return }
    $script:Steps.Clear()
    $Timer.Stop()
    if ($script:Run -and -not $script:Run.Process.HasExited) { $script:Run.Process.Kill() }
})

try {
    if ($Screenshot) {
        $Form.StartPosition = 'Manual'
        $Form.Location = New-Object System.Drawing.Point(-4000, -4000)
        $Form.ShowInTaskbar = $false
        $Form.Show()
        Update-Status
        [System.Windows.Forms.Application]::DoEvents()
        $bmp = New-Object System.Drawing.Bitmap($Form.Width, $Form.Height)
        $Form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $Form.Width, $Form.Height)))
        $bmp.Save($Screenshot, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        $Form.Close()
    } else {
        $Form.Add_Shown({
            Invoke-Safe {
                Update-Status
                if (-not $script:Repo) { Write-Log 'The game is not on this PC yet. Press "Set up on this PC".' }
            }
        })
        [void]$Form.ShowDialog()
    }
} catch {
    [void][System.Windows.Forms.MessageBox]::Show("The launcher could not start:`r`n`r`n$($_.Exception.Message)", 'MX-5 Racing')
    exit 1
}
