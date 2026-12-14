# install.ps1 — Préparation de Windows et installation de MetalEmacs
# Windows 10/11
#
# Usage, dans PowerShell ouvert NORMALEMENT (pas « en tant qu'administrateur ») :
#
#   irm https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/install.ps1 | iex
#
# Le script prépare le système (HOME, politique d'exécution), installe Scoop,
# 7zip, Git et Emacs par Scoop, puis clone le dépôt dans $HOME\.emacs.d.
# Il est idempotent : on peut le relancer pour compléter ou réparer une
# installation.  Les outils facultatifs (Miniconda, SWI-Prolog, Quarto,
# MSYS2/epdfinfo, agents IA…) restent du ressort de l'Assistant de MetalEmacs.
#
# Tout est enveloppé dans un bloc : avec « | iex », un « exit » fermerait
# la fenêtre PowerShell de l'utilisateur.

& {
    $ErrorActionPreference = 'Stop'
    $Depot      = 'https://github.com/JacquesLadouceur/metalemacs.git'
    $EmacsMin   = 29
    $Horodatage = Get-Date -Format 'yyyyMMdd-HHmmss'

    function Info($m)  { Write-Host "`n==> $m" -ForegroundColor Cyan }
    function Ok($m)    { Write-Host "  [ok] $m" -ForegroundColor Green }
    function Avert($m) { Write-Host "  [!]  $m" -ForegroundColor Yellow }

    function Mettre-DeCote($chemin) {
        if (Test-Path -LiteralPath $chemin) {
            $nouveau = "$(Split-Path $chemin -Leaf).sauvegarde-$Horodatage"
            Rename-Item -LiteralPath $chemin -NewName $nouveau
            Avert "$chemin existait : renommé en $nouveau"
        }
    }

    function Ajouter-AuPath($dossier) {
        if (($env:PATH -split ';') -notcontains $dossier) { $env:PATH = "$dossier;$env:PATH" }
    }

    function Verifier-Commande($code, $quoi) {
        if ($code -ne 0) { throw "Échec : $quoi (code $code)." }
    }

    # Scoop et l'installateur de Scoop héritent des variables de préférence :
    # avec « Stop », leurs simples avertissements internes deviendraient
    # fatals.  On les exécute donc avec « Continue », en portée locale.
    function Lancer-Scoop {
        $ErrorActionPreference = 'Continue'
        scoop @args
    }

    function Lancer-Git {
        $ErrorActionPreference = 'Continue'
        git @args
    }

    function Installer-PaquetScoop($paquet, $dossierScoop) {
        $nom = ($paquet -split '/')[-1]
        if (Test-Path (Join-Path $dossierScoop "apps\$nom\current")) {
            Ok "$nom déjà installé"
        } else {
            Lancer-Scoop install $paquet
            if (-not (Test-Path (Join-Path $dossierScoop "apps\$nom\current"))) {
                throw "Échec de l'installation de $nom par Scoop."
            }
            Ok "$nom installé"
        }
    }

    try {
        # ── Système ─────────────────────────────────────────────────────
        Info 'Système'
        if ([Environment]::OSVersion.Version.Major -lt 10) {
            throw 'MetalEmacs requiert Windows 10 ou 11.'
        }
        $identite = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        if ($identite.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            throw "Ouvrez PowerShell normalement, pas « en tant qu'administrateur » : Scoop s'installe par utilisateur."
        }
        Ok "Windows $([Environment]::OSVersion.Version) ($env:PROCESSOR_ARCHITECTURE)"

        # HOME : Emacs s'en sert pour trouver .emacs.d ; l'Assistant le vérifie.
        $homeUtil = [Environment]::GetEnvironmentVariable('HOME', 'User')
        if (-not $homeUtil -or -not (Test-Path -LiteralPath $homeUtil)) {
            $homeUtil = $env:USERPROFILE
            [Environment]::SetEnvironmentVariable('HOME', $homeUtil, 'User')
            Ok "HOME défini : $homeUtil"
        } else {
            Ok "HOME : $homeUtil"
        }
        $env:HOME = $homeUtil

        # Politique d'exécution : nécessaire aux commandes .ps1 de Scoop.
        $politique = Get-ExecutionPolicy -Scope CurrentUser
        if ($politique -in 'Undefined', 'Restricted', 'AllSigned') {
            try {
                Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
                Ok 'Politique d''exécution : RemoteSigned (utilisateur)'
            } catch {
                Avert "Politique d'exécution non modifiable (stratégie de groupe ?) : $($_.Exception.Message)"
            }
        } else {
            Ok "Politique d'exécution : $politique"
        }

        # ── Scoop ───────────────────────────────────────────────────────
        Info 'Scoop'
        $dossierScoop = [Environment]::GetEnvironmentVariable('SCOOP', 'User')
        if (-not $dossierScoop) {
            # Même emplacement que celui retenu par l'Assistant (metal-deps.el).
            $dossierScoop = Join-Path $env:HOME 'scoop'
            [Environment]::SetEnvironmentVariable('SCOOP', $dossierScoop, 'User')
        }
        $env:SCOOP = $dossierScoop
        Ajouter-AuPath (Join-Path $dossierScoop 'shims')

        if (Get-Command scoop -ErrorAction SilentlyContinue) {
            Ok "Scoop déjà installé ($dossierScoop)"
        } else {
            & {
                $ErrorActionPreference = 'Continue'
                Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
            }
            Ajouter-AuPath (Join-Path $dossierScoop 'shims')
            if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
                throw 'Scoop introuvable après son installation.'
            }
            Ok "Scoop installé ($dossierScoop)"
        }

        # ── Prérequis ───────────────────────────────────────────────────
        Info 'Prérequis'
        Installer-PaquetScoop '7zip' $dossierScoop
        if (Get-Command git -ErrorAction SilentlyContinue) {
            Ok "Git déjà disponible ($((Get-Command git).Source))"
        } else {
            Installer-PaquetScoop 'git' $dossierScoop
        }

        # ── Emacs ───────────────────────────────────────────────────────
        Info 'Emacs'
        if (-not (Test-Path (Join-Path $dossierScoop 'buckets\extras'))) {
            Lancer-Scoop bucket add extras
            if (-not (Test-Path (Join-Path $dossierScoop 'buckets\extras'))) {
                throw 'Impossible d''ajouter le dépôt Scoop « extras ».'
            }
        }
        Installer-PaquetScoop 'extras/emacs' $dossierScoop

        $emacsExe = Join-Path $dossierScoop 'apps\emacs\current\bin\emacs.exe'
        $ligne = (& $emacsExe --version | Select-Object -First 1)
        $version = 0
        if ($ligne -match '^GNU Emacs (\d+)') { $version = [int]$Matches[1] }
        if ($version -lt $EmacsMin) {
            throw "Emacs $version détecté ; MetalEmacs requiert Emacs $EmacsMin ou plus récent (scoop update emacs)."
        }
        Ok "Emacs $version"

        foreach ($ancien in "$env:ProgramFiles\Emacs", "${env:ProgramFiles(x86)}\Emacs") {
            if ($ancien -and (Test-Path -LiteralPath $ancien)) {
                Avert "Un autre Emacs est installé dans $ancien (winget ?)."
                Avert 'Pour éviter de lancer le mauvais : winget uninstall GNU.Emacs'
            }
        }

        # ── Dépôt MetalEmacs ────────────────────────────────────────────
        Info 'Dépôt MetalEmacs'
        $cible = Join-Path $env:HOME '.emacs.d'
        $origine = $null
        if (Test-Path -LiteralPath (Join-Path $cible '.git')) {
            $origine = Lancer-Git -C $cible remote get-url origin 2>$null
        }
        if ($origine -match 'JacquesLadouceur/metalemacs') {
            Ok "Déjà cloné dans $cible — mise à jour"
            Lancer-Git -C $cible pull --ff-only
            if ($LASTEXITCODE -ne 0) {
                Avert 'Mise à jour impossible (modifications locales ?) : utilisez M-x metal-mise-a-jour-github dans Emacs.'
            }
        } else {
            Mettre-DeCote $cible
            Lancer-Git clone $Depot $cible
            Verifier-Commande $LASTEXITCODE 'clonage du dépôt'
            Ok "Cloné dans $cible"
        }

        # Ces fichiers ont priorité sur .emacs.d\init.el.
        Mettre-DeCote (Join-Path $env:HOME '.emacs')
        Mettre-DeCote (Join-Path $env:HOME '.emacs.el')

        # ── Fin ─────────────────────────────────────────────────────────
        Info 'Installation terminée'
        Write-Host @'

  1. Fermez cette fenêtre PowerShell (HOME et SCOOP ne s'appliquent
     qu'aux nouvelles sessions).
  2. Lancez Emacs depuis le menu Démarrer (« Emacs », parfois rangé
     dans un dossier « Scoop Apps »).
     Le premier démarrage télécharge les paquets : 5 à 15 minutes.
  3. Ouvrez ensuite l'Assistant pour installer les outils voulus
     (Miniconda, SWI-Prolog, Quarto, MSYS2 et epdfinfo, agents IA…).

'@
    } catch {
        Write-Host "`n[X] $($_.Exception.Message)`n" -ForegroundColor Red
        Write-Host '    Corrigez le problème puis relancez le script : il reprend là où il s''est arrêté.' -ForegroundColor Red
    }
}
