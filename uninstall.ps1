# uninstall.ps1 — Désinstallation complète de MetalEmacs sous Windows
#
# Usage, dans PowerShell ouvert normalement (Emacs fermé) :
#
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/uninstall.ps1)))
#
# Options, à ajouter à la fin de cette ligne :
#
#   -Tout               répond « oui » aux étapes 1 à 4, sans questions
#   -AvecGestionnaire   retire aussi Scoop — jamais implicite : Scoop sert
#                       sans doute à d'autres logiciels
#
# Étapes, chacune confirmée séparément :
#   1. MetalEmacs : $HOME\.emacs.d (données personnelles archivées d'abord)
#   2. Outils installés par l'Assistant (Miniconda, Quarto, SWI-Prolog,
#      MSYS2, MiKTeX, Node.js, CLI des agents IA…), ainsi que leurs copies
#      posées hors de l'Assistant (winget, installateurs officiels)
#   3. Comptes et réglages des agents IA (~\.claude, ~\.codex…)
#   4. Emacs et les prérequis posés par install.ps1 (HOME, dépôt extras…)
#   5. Scoop (seulement avec -AvecGestionnaire ou sur demande)
#
# Jamais touché : Documents\MetalEmacs (signets, profils personnels…) et la
# politique d'exécution.

param([switch]$Tout, [switch]$AvecGestionnaire)

& {
    $ErrorActionPreference = 'Stop'
    $Horodatage = Get-Date -Format 'yyyyMMdd-HHmmss'
    $Restes = New-Object System.Collections.Generic.List[string]

    function Info($m)  { Write-Host "`n==> $m" -ForegroundColor Cyan }
    function Ok($m)    { Write-Host "  [ok] $m" -ForegroundColor Green }
    function Avert($m) { Write-Host "  [!]  $m" -ForegroundColor Yellow }
    function Reste($m) { Avert $m; $Restes.Add($m) }
    function Lister($elements) { foreach ($e in $elements) { Write-Host "      - $e" } }

    function Confirmer($question, $defaut = 'n', [switch]$IgnorerTout) {
        if ($Tout -and -not $IgnorerTout) { return $true }
        $invite = if ($defaut -eq 'o') { '[O/n]' } else { '[o/N]' }
        $rep = Read-Host "`n  $question $invite"
        if (-not $rep) { $rep = $defaut }
        return ($rep -match '^[oOyY]')
    }

    function Lancer-Scoop {
        $ErrorActionPreference = 'Continue'
        scoop @args
    }

    function Supprimer($chemin) {
        if (-not (Test-Path -LiteralPath $chemin)) { return }
        try {
            Remove-Item -LiteralPath $chemin -Recurse -Force
        } catch {
            # Chemins trop longs (straight.el, MSYS2) : rd sait les traiter.
            cmd /c "rd /s /q `"\\?\$chemin`"" 2>$null
        }
        if (Test-Path -LiteralPath $chemin) { Reste "Impossible de supprimer $chemin" }
        else { Ok "Supprimé : $chemin" }
    }

    # Retire un dossier de la variable PATH de l'utilisateur.
    function Retirer-DuPathUtilisateur($dossier) {
        $path = [Environment]::GetEnvironmentVariable('PATH', 'User')
        if (-not $path) { return }
        $entrees = $path -split ';' | Where-Object { $_ -and ($_.TrimEnd('\') -ne $dossier.TrimEnd('\')) }
        $nouveau = $entrees -join ';'
        if ($nouveau -ne $path) {
            [Environment]::SetEnvironmentVariable('PATH', $nouveau, 'User')
            Ok "Retiré du PATH : $dossier"
        }
    }

    # Retire le bloc « #region conda initialize » des profils PowerShell.
    function Retirer-CondaInit {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        foreach ($p in "$docs\WindowsPowerShell\profile.ps1", "$docs\PowerShell\profile.ps1",
                       "$docs\WindowsPowerShell\Microsoft.PowerShell_profile.ps1",
                       "$docs\PowerShell\Microsoft.PowerShell_profile.ps1") {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            $texte = [IO.File]::ReadAllText($p)
            $nouveau = [regex]::Replace($texte, '(?s)#region conda initialize.*?#endregion\r?\n?', '')
            if ($nouveau -ne $texte) {
                Copy-Item -LiteralPath $p "$p.avant-desinstallation-$Horodatage"
                [IO.File]::WriteAllText($p, $nouveau, (New-Object Text.UTF8Encoding $true))
                Ok "Bloc conda retiré de $p"
            }
        }
        # conda init cmd.exe pose un AutoRun dans le registre
        $cle = 'HKCU:\Software\Microsoft\Command Processor'
        $autorun = (Get-ItemProperty -Path $cle -Name AutoRun -ErrorAction SilentlyContinue).AutoRun
        if ($autorun -match 'conda') {
            Remove-ItemProperty -Path $cle -Name AutoRun
            Ok 'AutoRun de conda retiré du registre'
        }
    }

    $Cible = Join-Path $env:USERPROFILE '.emacs.d'
    $homeUtil = [Environment]::GetEnvironmentVariable('HOME', 'User')
    if ($homeUtil -and (Test-Path -LiteralPath $homeUtil)) { $Cible = Join-Path $homeUtil '.emacs.d' }

    $DossierScoop = [Environment]::GetEnvironmentVariable('SCOOP', 'User')
    if (-not $DossierScoop) { $DossierScoop = Join-Path $env:USERPROFILE 'scoop' }
    $ScoopPresent = Test-Path (Join-Path $DossierScoop 'shims\scoop.ps1')
    if ($ScoopPresent) { $env:PATH = "$DossierScoop\shims;$env:PATH" }

    function Scoop-Installe($nom) { Test-Path (Join-Path $DossierScoop "apps\$nom\current") }

    function Scoop-Retirer($noms) {
        foreach ($n in $noms) {
            if (-not (Scoop-Installe $n)) { continue }
            Lancer-Scoop uninstall $n -p
            if (Scoop-Installe $n) { Reste "$n : échec de scoop uninstall" }
            else { Ok "$n retiré (Scoop)" }
        }
    }

    $AgentsNpm = '@anthropic-ai/claude-code', '@openai/codex'
    # Ordre voulu : nodejs en dernier, après les CLI npm.
    $OutilsScoop = 'miniconda3', 'quarto', 'swipl', 'ghostscript', 'poppler', 'draw.io',
                   'ripgrep', 'ffmpeg', 'miktex', 'msys2', 'sumatrapdf', 'claude-code',
                   'codex', 'nodejs', 'nodejs-lts'
    $DossierAgy = Join-Path $env:LOCALAPPDATA 'agy'
    $ReglagesAgents = "$env:USERPROFILE\.claude", "$env:USERPROFILE\.claude.json",
                      "$env:USERPROFILE\.codex", "$env:USERPROFILE\.gemini\antigravity-cli",
                      "$env:USERPROFILE\.config\antigravity"

    # ── Programmes déclarés au registre (winget, installateurs officiels) ──
    # Ce que l'Assistant installe passe par Scoop, qui n'inscrit rien au
    # registre.  Ce qu'on y trouve sous ces noms vient donc d'une
    # ancienne installation ou d'un installateur officiel : à l'Assistant,
    # ces copies paraissent présentes mais il n'en retrouve pas les
    # composants (voir l'avertissement du README).
    $MotifEmacs  = '^(GNU )?Emacs\b'
    $MotifOutils = '^(MSYS2|Quarto|MiKTeX|SWI-Prolog|Miniconda3?|Anaconda3?|GPL Ghostscript|Ghostscript|draw\.io|Node\.js|SumatraPDF)\b'

    function Trouver-Programmes($motif) {
        $cles = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
        Get-ItemProperty -Path $cles -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -match $motif -and $_.UninstallString -and -not $_.SystemComponent } |
            Sort-Object DisplayName -Unique
    }

    function Retirer-EntreeOrpheline($entree, $pourTous) {
        $nom = $entree.DisplayName
        $cle = $entree.PSPath -replace '^Microsoft\.PowerShell\.Core\\Registry::', 'Registry::'
        $dossier = $entree.InstallLocation
        Write-Host "      $nom : désinstalleur introuvable, retrait de l'entrée orpheline$(if ($pourTous) { ' (fenêtre UAC à accepter)' })…"
        $cmd = "Remove-Item -LiteralPath '$cle' -Recurse -Force"
        if ($dossier -and (Test-Path -LiteralPath $dossier)) {
            $cmd += "; Remove-Item -LiteralPath '$dossier' -Recurse -Force"
        }
        try {
            if ($pourTous) {
                Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden `
                    -ArgumentList '-NoProfile', '-Command', $cmd
            } else {
                Invoke-Expression $cmd
            }
        } catch {
            Reste "$nom : entrée orpheline non retirée ($($_.Exception.Message))"
            return
        }
        if (Test-Path -LiteralPath $entree.PSPath) { Reste "$nom : entrée orpheline toujours au registre" }
        else { Ok "$nom : entrée orpheline retirée" }
    }

    # Lance le désinstalleur déclaré par ENTREE, en silence quand on sait
    # le faire, et attend que l'entrée quitte le registre.
    function Desinstaller-Programme($entree) {
        $nom = $entree.DisplayName
        $chaine = if ($entree.QuietUninstallString) { $entree.QuietUninstallString } else { $entree.UninstallString }
        # UninstallString : « "C:\…\Uninstall.exe" /x », mais aussi, sans
        # guillemets, « C:\Program Files\Emacs\Uninstall.exe » — c'est le cas
        # de GNU Emacs.  Couper au premier espace donnerait « C:\Program ».
        if ($chaine -match '^\s*"([^"]+)"\s*(.*)$') { $exe = $Matches[1]; $argsDes = $Matches[2] }
        elseif ($chaine -match '^\s*(.+?\.exe)(\s+.*)?$') { $exe = $Matches[1]; $argsDes = $Matches[2] }
        else { $exe = $chaine.Trim(); $argsDes = '' }
        $argsDes = "$argsDes".Trim()
        $pourTous = $entree.PSPath -like '*HKEY_LOCAL_MACHINE*'
        # Entrée orpheline : le désinstalleur a disparu (désinstallation
        # interrompue, dossier effacé à la main).  Windows ne peut plus rien
        # en faire — « Windows ne trouve pas …\Uninstall.exe » — : on retire
        # nous-mêmes le dossier restant et l'entrée du registre.
        if ($exe -notmatch 'msiexec' -and -not (Test-Path -LiteralPath $exe)) {
            Retirer-EntreeOrpheline $entree $pourTous
            return
        }
        $silencieux = $true
        $fichier = Split-Path $exe -Leaf
        if ($exe -match 'msiexec') {
            $argsDes = ($argsDes -replace '/I', '/X') + ' /qn /norestart'
        } elseif ($entree.QuietUninstallString) {
            # déjà silencieux par construction
        } elseif ($nom -match '^MSYS2') {
            $argsDes = 'pr --confirm-command'                    # Qt Installer Framework
        } elseif ($fichier -match '^unins\d+\.exe$') {
            $argsDes = "$argsDes /VERYSILENT /SUPPRESSMSGBOXES /NORESTART".Trim()   # Inno Setup
        } elseif ($fichier -match '^(uninst|uninstall)') {
            $argsDes = "$argsDes /S".Trim()                       # NSIS
        } else {
            $silencieux = $false                                  # inconnu : fenêtre normale
        }
        $note = @()
        if ($pourTous) { $note += 'fenêtre UAC à accepter' }
        if (-not $silencieux) { $note += 'suivez la fenêtre du désinstalleur' }
        Write-Host "      Désinstallation de $nom$(if ($note) { ' (' + ($note -join ', ') + ')' })…"
        try {
            $params = @{ FilePath = $exe; PassThru = $true }
            if ($argsDes) { $params.ArgumentList = $argsDes }
            if ($pourTous) { $params.Verb = 'RunAs' }
            $proc = Start-Process @params
        } catch {
            Reste "$nom : désinstallation refusée ou impossible ($($_.Exception.Message))"
            return
        }
        # On ne bloque pas sur le processus (Start-Process -Wait resterait
        # muet tout du long) : on surveille, avec des points de progression,
        # le processus ET l'entrée du registre — beaucoup de désinstalleurs
        # (NSIS notamment) se recopient dans %TEMP% et rendent la main
        # aussitôt, l'entrée ne disparaissant qu'à la vraie fin.
        $delai = if ($silencieux) { 300 } else { 900 }
        $cle = $entree.PSPath
        Write-Host "      En cours (au plus $([int]($delai / 60)) min) ; une fenêtre peut attendre une réponse"
        Write-Host -NoNewline '      derrière celle-ci, dans la barre des tâches '
        for ($i = 0; $i -lt $delai; $i++) {
            $actif = try { $proc -and -not $proc.HasExited } catch { $false }
            if (-not $actif -and -not (Test-Path -LiteralPath $cle)) { break }
            Start-Sleep -Seconds 1
            if ($i % 3 -eq 2) { Write-Host -NoNewline '.' }
        }
        Write-Host ''
        if (Test-Path -LiteralPath $cle) {
            Reste "$nom toujours installé : Paramètres > Applications > $nom > Désinstaller"
        } else {
            Ok "$nom retiré"
            $dossier = $entree.InstallLocation
            if ($dossier -and (Test-Path -LiteralPath $dossier)) { Supprimer $dossier }
        }
    }

    # ── Étape 1 : MetalEmacs ─────────────────────────────────────────────
    function Archiver-Donnees {
        $dossierDest = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'MetalEmacs'
        if (-not (Test-Path -LiteralPath $dossierDest)) { $dossierDest = $env:USERPROFILE }
        $dest = Join-Path $dossierDest "sauvegarde-emacs.d-$Horodatage.zip"
        $exclus = '^(straight|eln-cache|auto-save-list|auto-saves|backups|var|url|transient|zip|org-persist|elpa|icones/twemoji)/'

        if (Test-Path -LiteralPath (Join-Path $Cible '.git')) {
            $ErrorActionPreference = 'Continue'
            $fichiers = @(git -C $Cible -c core.quotepath=false ls-files --others) + @(git -C $Cible -c core.quotepath=false ls-files --modified)
        } else {
            $fichiers = Get-ChildItem -LiteralPath $Cible -Recurse -File |
                ForEach-Object { $_.FullName.Substring($Cible.Length + 1).Replace('\', '/') }
        }
        $fichiers = $fichiers | Where-Object { $_ -and $_ -notmatch $exclus -and $_ -notmatch '(\.elc|\.eln|~)$' } |
            Sort-Object -Unique
        if (-not $fichiers) { Ok 'Aucune donnée personnelle à archiver'; return }

        $liste = [IO.Path]::GetTempFileName()
        [IO.File]::WriteAllLines($liste, [string[]]$fichiers)
        # tar.exe (fourni avec Windows 10 1803+) écrit un zip avec --format zip
        & "$env:SystemRoot\System32\tar.exe" -a -c -f $dest -C $Cible -T $liste
        $code = $LASTEXITCODE
        Remove-Item $liste -Force
        if ($code -ne 0 -or -not (Test-Path -LiteralPath $dest)) {
            throw "Archivage impossible : $Cible n'a PAS été supprimé."
        }
        Ok "Données personnelles archivées : $dest ($($fichiers.Count) fichiers)"
    }

    function Etape-MetalEmacs {
        Info '1. MetalEmacs'
        if (-not (Test-Path -LiteralPath $Cible)) { Ok "$Cible absent" }
        else {
            Write-Host "      $Cible sera supprimé ; vos fichiers personnels qui s'y trouvent"
            Write-Host '      (corbeille, notes, calendriers, préférences…) seront d''abord archivés.'
            if (Confirmer "Supprimer MetalEmacs ($Cible) ?" 'o') {
                Archiver-Donnees
                Supprimer $Cible
                Get-ChildItem -LiteralPath (Split-Path $Cible) -Filter '.emacs.d.sauvegarde-*' -Force -ErrorAction SilentlyContinue |
                    ForEach-Object { Supprimer $_.FullName }
            }
        }
        # Serveur epdfinfo installé par l'Assistant, hors de .emacs.d
        Supprimer (Join-Path $env:LOCALAPPDATA 'MetalEmacs')
        Ok 'Documents\MetalEmacs est conservé (signets, profils personnels…)'
    }

    # ── Étape 2 : outils de l'Assistant ──────────────────────────────────
    function Etape-Outils {
        Info '2. Outils installés par l''Assistant'
        $presents = @()
        $npm = Get-Command npm -ErrorAction SilentlyContinue
        $agentsPresents = @()
        if ($npm) {
            foreach ($a in $AgentsNpm) {
                $ErrorActionPreference = 'Continue'
                npm ls -g --depth=0 $a *> $null
                if ($LASTEXITCODE -eq 0) { $agentsPresents += $a; $presents += "$a (npm)" }
                $ErrorActionPreference = 'Stop'
            }
        }
        if (Test-Path -LiteralPath $DossierAgy) { $presents += 'agy (Antigravity)' }
        $scoopPresents = @($OutilsScoop | Where-Object { Scoop-Installe $_ })
        $presents += $scoopPresents | ForEach-Object { "$_ (Scoop)" }
        foreach ($d in "$env:USERPROFILE\miniconda3", "$env:USERPROFILE\.conda", "$env:USERPROFILE\.condarc") {
            if (Test-Path -LiteralPath $d) { $presents += $d }
        }
        $horsScoop = @(Trouver-Programmes $MotifOutils)
        foreach ($p in $horsScoop) { $presents += "$($p.DisplayName) (installateur officiel ou winget)" }
        if (-not $presents) { Ok 'Aucun outil à retirer'; return }
        Write-Host '      Seront retirés (y compris les copies posées hors de l''Assistant) :'
        Lister $presents
        if (-not (Confirmer 'Retirer ces outils ?' 'o')) { return }

        foreach ($a in $agentsPresents) {
            $ErrorActionPreference = 'Continue'
            npm uninstall -g $a *> $null
            if ($LASTEXITCODE -eq 0) { Ok "$a retiré (npm)" } else { Reste "$a : échec de npm uninstall -g" }
            $ErrorActionPreference = 'Stop'
        }
        if (Test-Path -LiteralPath $DossierAgy) {
            Supprimer $DossierAgy
            Retirer-DuPathUtilisateur (Join-Path $DossierAgy 'bin')
        }
        Scoop-Retirer $scoopPresents
        foreach ($p in $horsScoop) { Desinstaller-Programme $p }
        Supprimer "$env:USERPROFILE\miniconda3"
        Supprimer "$env:USERPROFILE\.conda"
        Supprimer "$env:USERPROFILE\.condarc"
        Retirer-CondaInit
    }

    # ── Étape 3 : comptes et réglages des agents IA ──────────────────────
    function Etape-Agents {
        Info '3. Comptes et réglages des agents IA'
        $presents = @($ReglagesAgents | Where-Object { Test-Path -LiteralPath $_ })
        if (-not $presents) { Ok 'Rien à retirer'; return }
        Write-Host '      Déconnecte les agents et efface leurs réglages et historiques,'
        Write-Host '      y compris pour un usage hors de MetalEmacs :'
        Lister $presents
        if (-not (Confirmer 'Supprimer ces dossiers ?' 'n')) { return }
        foreach ($p in $presents) { Supprimer $p }
        $gemini = "$env:USERPROFILE\.gemini"
        if ((Test-Path $gemini) -and -not (Get-ChildItem $gemini -Force)) { Remove-Item $gemini }
    }

    # ── Étape 4 : Emacs et prérequis ─────────────────────────────────────
    function Etape-Emacs {
        Info '4. Emacs et prérequis posés par install.ps1'
        $paquets = @('emacs', 'git', '7zip' | Where-Object { Scoop-Installe $_ })
        $presents = @($paquets | ForEach-Object { "$_ (Scoop)" })
        $bucketExtras = Test-Path (Join-Path $DossierScoop 'buckets\extras')
        if ($bucketExtras) { $presents += 'dépôt Scoop « extras » (s''il ne sert plus)' }
        if ($homeUtil -eq $env:USERPROFILE) { $presents += 'variable d''environnement HOME' }
        # Un Emacs posé par winget ou par l'installateur officiel (ancienne
        # procédure du README) doit partir aussi.  On le repère par le
        # registre des programmes installés, et non par un chemin : il se
        # range dans un sous-dossier versionné (Emacs\emacs-30.2\bin) et
        # peut être installé pour tous ou pour le seul utilisateur.
        $emacsSysteme = @(Trouver-Programmes $MotifEmacs)
        foreach ($e in $emacsSysteme) {
            $presents += "$($e.DisplayName) (winget ou installateur officiel)"
        }
        if (-not $presents) { Ok 'Rien à retirer'; return }
        Lister $presents
        if (-not (Confirmer 'Retirer ces éléments ?' 'o')) { return }

        Scoop-Retirer $paquets
        foreach ($e in $emacsSysteme) { Desinstaller-Programme $e }
        if ($bucketExtras) {
            # Ne retirer « extras » que si plus aucune application n'en vient.
            $utilise = Get-ChildItem (Join-Path $DossierScoop 'apps') -Directory -ErrorAction SilentlyContinue |
                Where-Object {
                    $f = Join-Path $_.FullName 'current\install.json'
                    (Test-Path $f) -and ((Get-Content $f -Raw | ConvertFrom-Json).bucket -eq 'extras')
                }
            if ($utilise) { Ok "Dépôt « extras » conservé (encore utilisé par $(($utilise.Name) -join ', '))" }
            else { Lancer-Scoop bucket rm extras; Ok 'Dépôt Scoop « extras » retiré' }
        }
        if ($homeUtil -eq $env:USERPROFILE) {
            [Environment]::SetEnvironmentVariable('HOME', $null, 'User')
            Ok 'Variable HOME retirée'
        }
    }

    # ── Étape 5 : Scoop ──────────────────────────────────────────────────
    function Etape-Gestionnaire {
        if (-not (Test-Path (Join-Path $DossierScoop 'shims\scoop.ps1'))) { return }
        Info '5. Scoop'
        $apps = @(Get-ChildItem (Join-Path $DossierScoop 'apps') -Directory -ErrorAction SilentlyContinue |
                  Where-Object Name -ne 'scoop')
        Write-Host "      Scoop gère encore $($apps.Count) application(s) : les retirer TOUTES"
        Write-Host '      est le prix de sa désinstallation.'
        if ($apps) { Lister ($apps.Name) }
        if (-not $AvecGestionnaire -and -not (Confirmer 'Désinstaller Scoop et tout ce qu''il gère ?' 'n' -IgnorerTout)) {
            Ok 'Scoop conservé'; return
        }
        Lancer-Scoop uninstall scoop
        # « scoop uninstall scoop » laisse parfois des jonctions derrière lui.
        Supprimer $DossierScoop
        [Environment]::SetEnvironmentVariable('SCOOP', $null, 'User')
        Retirer-DuPathUtilisateur (Join-Path $DossierScoop 'shims')
        Ok 'Variable SCOOP retirée'
    }

    # ── Programme principal ─────────────────────────────────────────────
    try {
        $identite = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        if ($identite.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            throw 'Ouvrez PowerShell normalement, pas « en tant qu''administrateur ».'
        }
        if (Get-Process -Name emacs, runemacs -ErrorAction SilentlyContinue) {
            throw 'Emacs est ouvert : quittez-le, puis relancez ce script.'
        }

        Write-Host "`nDésinstallation de MetalEmacs" -ForegroundColor White
        if ($Tout) { Write-Host '  Mode -Tout : aucune question avant l''étape Scoop.' }

        Etape-MetalEmacs
        Etape-Outils
        Etape-Agents
        Etape-Emacs
        Etape-Gestionnaire

        Info 'Désinstallation terminée'
        if ($Restes.Count) { Write-Host '  Reste à régler à la main :'; Lister $Restes }
        Write-Host '  Fermez cette fenêtre PowerShell : les variables PATH, HOME et SCOOP'
        Write-Host '  ne sont à jour que dans les nouvelles sessions.'
        Write-Host ''
    } catch {
        Write-Host "`n[X] $($_.Exception.Message)`n" -ForegroundColor Red
    }
}
