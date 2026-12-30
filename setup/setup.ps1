# ============================================================
# STUDENT GITHUB SETUP
# Push a project to an existing GitHub organization repository
# Windows PowerShell 5.1+
# ============================================================

$ErrorActionPreference = "Stop"

# ------------------------------------------------------------
# 1. Helper functions
# ------------------------------------------------------------

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Message)
    Write-Host "[SUCCESS] $Message" -ForegroundColor Green
}

function Write-WarningMessage {
    param([string]$Message)
    Write-Host "[WARNING] $Message" -ForegroundColor Yellow
}

function Read-Required {
    param([string]$Prompt)
    do {
        $value = Read-Host $Prompt
    } while ([string]::IsNullOrWhiteSpace($value))
    return $value.Trim()
}

# Runs a git command, echoes its output, and throws on a non-zero exit.
function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $output = @(& git --no-pager @Arguments 2>&1)
    $exitCode = $LASTEXITCODE

    foreach ($line in $output) {
        Write-Host "$line"
    }

    if ($exitCode -ne 0) {
        throw "Git command failed: git $($Arguments -join ' ')"
    }
}

# Runs a git command and returns its output as trimmed text.
function Get-GitText {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $output = @(& git --no-pager @Arguments 2>&1)
    $exitCode = $LASTEXITCODE

    $message = ($output | ForEach-Object { "$_" }) -join "`n"

    if ($exitCode -ne 0) {
        throw "Git command failed: git $($Arguments -join ' ')`n$message"
    }

    return $message.Trim()
}

function Test-GitRef {
    param([string]$Reference)
    & git show-ref --verify --quiet $Reference
    return ($LASTEXITCODE -eq 0)
}

function Test-UnfinishedMerge {
    & git rev-parse -q --verify MERGE_HEAD *> $null
    return ($LASTEXITCODE -eq 0)
}

# ------------------------------------------------------------
# 2. Main setup
# ------------------------------------------------------------

try {

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "           STUDENT GITHUB SETUP" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Info "Project folder: $((Get-Location).Path)"

    # --------------------------------------------------------
    # 1. Check Git installation
    # --------------------------------------------------------

    Write-Info "Checking Git installation..."

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw "Git is not installed or not on PATH. Install Git for Windows first."
    }

    $gitVersion = Get-GitText -Arguments @("--version")
    Write-Success $gitVersion

    # A half-finished merge from a previous run must be resolved first.
    if (Test-Path ".git") {
        if (Test-UnfinishedMerge) {
            throw @"
An unfinished Git merge already exists.

Run:

    git status

Resolve any conflicts, then:

    git add .
    git commit

Run this setup script again after the merge is complete.
"@
        }
    }

    # --------------------------------------------------------
    # 2. Collect student Git identity
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Enter your Git identity."

    $studentName  = Read-Required "Enter your Git author name"
    $studentEmail = Read-Required "Enter your Git email"

    if ($studentEmail -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') {
        throw "Please enter a valid email address."
    }

    # --------------------------------------------------------
    # 3. Collect existing GitHub repository URL
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Enter your existing GitHub repository URL."

    $repoUrl = Read-Required "GitHub HTTPS repository URL"
    $repoUrl = $repoUrl.TrimEnd("/")

    if ($repoUrl -notmatch '^https://github\.com/[^/\s]+/[^/\s]+(?:\.git)?$') {
        throw "Invalid GitHub HTTPS repository URL."
    }

    if ($repoUrl -notmatch '\.git$') {
        $repoUrl += ".git"
    }

    Write-Info "Target repository: $repoUrl"

    # --------------------------------------------------------
    # 4. Initialize Git repository if required
    # --------------------------------------------------------

    if (-not (Test-Path ".git")) {
        Write-Info "Initializing Git repository..."
        Invoke-Git -Arguments @("init")
    }
    else {
        Write-Info "Existing Git repository detected."
    }

    # Configure the local identity now that a repository exists.
    Invoke-Git -Arguments @("config", "user.name",  $studentName)
    Invoke-Git -Arguments @("config", "user.email", $studentEmail)
    Write-Success "Git identity configured locally."

    # --------------------------------------------------------
    # 5. Switch local branch to main
    # --------------------------------------------------------

    Write-Info "Configuring main branch..."
    Invoke-Git -Arguments @("branch", "-M", "main")

    # --------------------------------------------------------
    # 6. Configure origin remote
    # --------------------------------------------------------

    $remoteNames = @(& git remote)

    if ($remoteNames -contains "origin") {

        $currentOrigin = (Get-GitText -Arguments @("remote", "get-url", "origin")).Trim()

        if ($currentOrigin -ne $repoUrl) {
            Write-WarningMessage "Existing origin points to another repository."
            Write-Host "Current: $currentOrigin"
            Write-Host "New:     $repoUrl"

            $changeOrigin = Read-Host "Change origin to the new repository? (Y/N)"
            if ($changeOrigin -notmatch '^(Y|y|YES|yes)$') {
                throw "Repository remote was not changed."
            }

            Invoke-Git -Arguments @("remote", "set-url", "origin", $repoUrl)
        }
        else {
            Write-Info "Origin already points to the correct repository."
        }
    }
    else {
        Invoke-Git -Arguments @("remote", "add", "origin", $repoUrl)
    }

    Write-Success "Origin configured."

    # --------------------------------------------------------
    # Verify repository access
    # (Git Credential Manager may open a browser sign-in here.)
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Checking GitHub repository access..."
    Invoke-Git -Arguments @("ls-remote", "origin")
    Write-Success "GitHub repository is accessible."

    # --------------------------------------------------------
    # 7. Stage project files
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Staging project files..."
    Invoke-Git -Arguments @("add", "-A")

    Write-Host ""
    Write-Info "Reviewing staged changes..."
    Invoke-Git -Arguments @("status", "--short")
    Invoke-Git -Arguments @("diff", "--cached", "--stat")

    # --------------------------------------------------------
    # 8. Create a commit when staged changes exist
    # --------------------------------------------------------

    & git --no-pager diff --cached --quiet
    $stagedExitCode = $LASTEXITCODE

    if ($stagedExitCode -eq 1) {

        $commitMessage = Read-Required "Enter commit message"
        Invoke-Git -Arguments @("commit", "-m", $commitMessage)
        Write-Success "Local commit created."

    }
    elseif ($stagedExitCode -eq 0) {
        Write-Info "No new staged changes to commit."
    }
    else {
        throw "Could not inspect staged changes."
    }

    $localHead = Get-GitText -Arguments @("rev-parse", "--verify", "HEAD")
    Write-Info "Local commit: $localHead"

    # --------------------------------------------------------
    # 9. Fetch and merge remote main (no force push)
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Fetching remote main branch..."
    Invoke-Git -Arguments @("fetch", "origin")

    if (Test-GitRef "refs/remotes/origin/main") {

        Write-Info "Remote main branch exists."

        & git merge-base --is-ancestor origin/main HEAD
        $ancestorExitCode = $LASTEXITCODE

        if ($ancestorExitCode -eq 0) {
            Write-Info "Local branch already contains remote main."
        }
        elseif ($ancestorExitCode -eq 1) {

            Write-Info "Merging remote main into local main..."

            & git --no-pager merge --no-edit --allow-unrelated-histories origin/main 2>&1 |
                ForEach-Object { Write-Host "$_" }
            $mergeExitCode = $LASTEXITCODE

            if ($mergeExitCode -ne 0) {
                throw @"
Merge could not be completed automatically.

Your existing work has NOT been force-pushed.

Run:

    git status

Resolve the reported conflicts, then:

    git add .
    git commit

Run this setup script again after the merge is complete.
"@
            }

            Write-Success "Remote main merged successfully."
        }
        else {
            throw "Could not compare local and remote Git history."
        }
    }
    else {
        Write-WarningMessage "Remote main does not exist yet."
        Write-Info "The first push will publish the local main branch."
    }

    # --------------------------------------------------------
    # Show final state before push
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Final Git status..."
    Invoke-Git -Arguments @("status", "--short", "--branch")

    $localHead = Get-GitText -Arguments @("rev-parse", "HEAD")

    # --------------------------------------------------------
    # 10. Request explicit approval before pushing
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "               PUSH APPROVAL" -ForegroundColor Yellow
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "Repository: $repoUrl"
    Write-Host "Branch:     main"
    Write-Host "Commit:     $localHead"

    $approval = Read-Host "Do you approve pushing to GitHub? (Y/N)"

    if ($approval -notmatch '^(Y|y|YES|yes)$') {
        Write-WarningMessage "Push cancelled by user."
        Write-Info "Your local commits are preserved."
        exit 0
    }

    # --------------------------------------------------------
    # Push to GitHub
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Pushing main to GitHub..."
    Invoke-Git -Arguments @("push", "-u", "origin", "main")
    Write-Success "Git push command completed."

    # --------------------------------------------------------
    # 11. Verify the pushed commit against GitHub
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Verifying GitHub remote commit..."

    $remoteOutput = Get-GitText -Arguments @("ls-remote", "origin", "refs/heads/main")
    $remoteHead   = ($remoteOutput -split '\s+')[0]
    $localHead    = Get-GitText -Arguments @("rev-parse", "HEAD")

    if ($remoteHead -ne $localHead) {
        throw "Remote verification failed. Local and remote commit hashes differ."
    }

    # --------------------------------------------------------
    # Success
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Green
    Write-Host "             SETUP COMPLETED" -ForegroundColor Green
    Write-Host "============================================" -ForegroundColor Green
    Write-Success "GitHub repository updated successfully."
    Write-Success "Branch: main"
    Write-Success "Verified commit: $remoteHead"

}
catch {

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Red
    Write-Host "                SETUP ERROR" -ForegroundColor Red
    Write-Host "============================================" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host ""
    Write-WarningMessage "Local project files have not been deleted."
    Write-WarningMessage "No force push was performed."
    exit 1
}