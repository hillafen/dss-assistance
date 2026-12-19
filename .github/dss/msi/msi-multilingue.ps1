# DSS-Informatique : réunit plusieurs MSI d'une même version (une langue chacun) en un seul MSI.
#
# Le MSI de base (anglais) reçoit, pour chaque autre langue, une transformation nommée d'après
# son code de langue Windows (1036 = français, 1031 = allemand). La liste des langues est ajoutée
# au résumé du MSI (propriété Template). Windows Installer applique alors tout seul la
# transformation qui correspond à la langue de Windows ; sinon le MSI reste en anglais.
# C'est la technique des « transformations de langue incorporées » (WiSubStg.vbs, WiLangId.vbs
# du SDK Windows), faite ici directement avec msi.dll.
#
# Usage : msi-multilingue.ps1 -Base en.msi -Langues @{ '1036' = 'fr.msi'; '1031' = 'de.msi' }
param(
    [Parameter(Mandatory = $true)] [string] $Base,
    [Parameter(Mandatory = $true)] [hashtable] $Langues
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class DssMsi {
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiOpenDatabase(string path, IntPtr persist, out IntPtr h);
    [DllImport("msi.dll")] static extern uint MsiCloseHandle(IntPtr h);
    [DllImport("msi.dll")] static extern uint MsiDatabaseCommit(IntPtr h);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiDatabaseOpenView(IntPtr db, string query, out IntPtr view);
    [DllImport("msi.dll")] static extern uint MsiViewExecute(IntPtr view, IntPtr record);
    [DllImport("msi.dll")] static extern uint MsiViewFetch(IntPtr view, out IntPtr record);
    [DllImport("msi.dll")] static extern uint MsiViewModify(IntPtr view, int mode, IntPtr record);
    [DllImport("msi.dll")] static extern uint MsiViewClose(IntPtr view);
    [DllImport("msi.dll")] static extern IntPtr MsiCreateRecord(uint count);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiRecordSetString(IntPtr r, uint field, string value);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiRecordGetString(IntPtr r, uint field, StringBuilder value, ref uint size);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiRecordSetStream(IntPtr r, uint field, string path);
    [DllImport("msi.dll")] static extern uint MsiRecordReadStream(IntPtr r, uint field, byte[] buffer, ref uint size);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiDatabaseGenerateTransform(IntPtr db, IntPtr dbRef, string file, int r1, int r2);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiCreateTransformSummaryInfo(IntPtr db, IntPtr dbRef, string file, int errors, int validation);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiGetSummaryInformation(IntPtr db, string path, uint updates, out IntPtr h);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiSummaryInfoGetProperty(IntPtr h, uint pid, out uint type, out int ivalue, IntPtr filetime, StringBuilder svalue, ref uint size);
    [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiSummaryInfoSetProperty(IntPtr h, uint pid, uint type, int ivalue, IntPtr filetime, string svalue);
    [DllImport("msi.dll")] static extern uint MsiSummaryInfoPersist(IntPtr h);

    const int LECTURE = 0, TRANSACTION = 1;
    const int MODIFIER_ASSIGNER = 3;     // msiViewModifyAssign
    const uint PID_TEMPLATE = 7, VT_LPSTR = 30;

    static void Ok(uint r, string quoi) {
        if (r != 0) throw new Exception(quoi + " : erreur Windows Installer " + r);
    }

    static IntPtr Ouvrir(string msi, int mode) {
        IntPtr h;
        Ok(MsiOpenDatabase(msi, (IntPtr)mode, out h), "Ouverture de " + msi);
        return h;
    }

    static string Texte(IntPtr r, uint champ) {
        uint taille = 0;
        var sb = new StringBuilder(1);
        uint res = MsiRecordGetString(r, champ, sb, ref taille);
        if (res == 234) { taille++; sb = new StringBuilder((int)taille); res = MsiRecordGetString(r, champ, sb, ref taille); }
        Ok(res, "Lecture d'un champ");
        return sb.ToString();
    }

    // Cabinets intégrés au MSI (colonne Cabinet de la table Media commençant par #).
    public static string[] Cabinets(string msi) {
        var liste = new List<string>();
        IntPtr db = Ouvrir(msi, LECTURE), vue;
        Ok(MsiDatabaseOpenView(db, "SELECT `Cabinet` FROM `Media`", out vue), "Requête Media");
        Ok(MsiViewExecute(vue, IntPtr.Zero), "Exécution Media");
        IntPtr r;
        while (MsiViewFetch(vue, out r) == 0) {
            string cab = Texte(r, 1);
            if (cab.StartsWith("#")) liste.Add(cab.Substring(1));
            MsiCloseHandle(r);
        }
        MsiViewClose(vue); MsiCloseHandle(vue); MsiCloseHandle(db);
        return liste.ToArray();
    }

    public static void ExtraireFlux(string msi, string nom, string fichier) {
        IntPtr db = Ouvrir(msi, LECTURE), vue, r;
        Ok(MsiDatabaseOpenView(db, "SELECT `Data` FROM `_Streams` WHERE `Name`='" + nom + "'", out vue), "Requête _Streams");
        Ok(MsiViewExecute(vue, IntPtr.Zero), "Exécution _Streams");
        Ok(MsiViewFetch(vue, out r), "Flux " + nom + " introuvable dans " + msi);
        var tampon = new byte[1 << 20];
        using (var sortie = File.Create(fichier)) {
            while (true) {
                uint n = (uint)tampon.Length;
                Ok(MsiRecordReadStream(r, 1, tampon, ref n), "Lecture du flux " + nom);
                if (n == 0) break;
                sortie.Write(tampon, 0, (int)n);
            }
        }
        MsiCloseHandle(r); MsiViewClose(vue); MsiCloseHandle(vue); MsiCloseHandle(db);
    }

    // Écrit (ou remplace) un flux (_Streams) ou une sous-base (_Storages) depuis un fichier.
    public static void Ecrire(string msi, string table, string nom, string fichier) {
        IntPtr db = Ouvrir(msi, TRANSACTION), vue;
        Ok(MsiDatabaseOpenView(db, "SELECT `Name`,`Data` FROM `" + table + "`", out vue), "Requête " + table);
        Ok(MsiViewExecute(vue, IntPtr.Zero), "Exécution " + table);
        IntPtr r = MsiCreateRecord(2);
        Ok(MsiRecordSetString(r, 1, nom), "Nom");
        Ok(MsiRecordSetStream(r, 2, fichier), "Fichier " + fichier);
        Ok(MsiViewModify(vue, MODIFIER_ASSIGNER, r), "Écriture de " + nom + " dans " + table);
        MsiCloseHandle(r); MsiViewClose(vue); MsiCloseHandle(vue);
        Ok(MsiDatabaseCommit(db), "Enregistrement de " + msi);
        MsiCloseHandle(db);
    }

    // Transformation qui fait passer de « reference » à « msi ».
    public static void Transformation(string msi, string reference, string fichier) {
        IntPtr db = Ouvrir(msi, LECTURE), dbRef = Ouvrir(reference, LECTURE);
        Ok(MsiDatabaseGenerateTransform(db, dbRef, fichier, 0, 0), "Création de la transformation " + fichier);
        Ok(MsiCreateTransformSummaryInfo(db, dbRef, fichier, 0, 0), "Résumé de la transformation " + fichier);
        MsiCloseHandle(dbRef); MsiCloseHandle(db);
    }

    public static string LireModele(string msi) {
        IntPtr db = Ouvrir(msi, LECTURE), si;
        Ok(MsiGetSummaryInformation(db, null, 0, out si), "Résumé");
        uint type; int iv; uint taille = 1024;
        var sb = new StringBuilder((int)taille);
        Ok(MsiSummaryInfoGetProperty(si, PID_TEMPLATE, out type, out iv, IntPtr.Zero, sb, ref taille), "Lecture de Template");
        MsiCloseHandle(si); MsiCloseHandle(db);
        return sb.ToString();
    }

    public static void EcrireModele(string msi, string valeur) {
        IntPtr db = Ouvrir(msi, TRANSACTION), si;
        Ok(MsiGetSummaryInformation(db, null, 20, out si), "Résumé");
        Ok(MsiSummaryInfoSetProperty(si, PID_TEMPLATE, VT_LPSTR, 0, IntPtr.Zero, valeur), "Écriture de Template");
        Ok(MsiSummaryInfoPersist(si), "Enregistrement du résumé");
        MsiCloseHandle(si);
        Ok(MsiDatabaseCommit(db), "Enregistrement de " + msi);
        MsiCloseHandle(db);
    }
}
'@

$Base = (Resolve-Path $Base).Path
$travail = Join-Path ([IO.Path]::GetTempPath()) ("dss-msi-" + [guid]::NewGuid())
New-Item -ItemType Directory $travail | Out-Null

# 1. Les fichiers du programme sont les mêmes dans toutes les langues : on recopie le cabinet du
#    MSI de base dans les autres, pour que les transformations ne contiennent que les textes.
$cabinets = [DssMsi]::Cabinets($Base)
foreach ($cab in $cabinets) {
    $fichierCab = Join-Path $travail $cab
    [DssMsi]::ExtraireFlux($Base, $cab, $fichierCab)
    foreach ($msi in $Langues.Values) {
        [DssMsi]::Ecrire((Resolve-Path $msi).Path, '_Streams', $cab, $fichierCab)
    }
}

# 2. Une transformation par langue, incorporée dans le MSI de base sous le nom de son code.
foreach ($code in $Langues.Keys) {
    $msi = (Resolve-Path $Langues[$code]).Path
    $mst = Join-Path $travail $code
    [DssMsi]::Transformation($msi, $Base, $mst)
    $taille = (Get-Item $mst).Length
    Write-Host ("Transformation {0} : {1:N0} octets" -f $code, $taille)
    if ($taille -gt 5MB) { throw "Transformation $code trop grosse : les fichiers du programme diffèrent entre les langues." }
    [DssMsi]::Ecrire($Base, '_Storages', $code, $mst)
}

# 3. Liste des langues dans le résumé (ex. « x64;1033,1036,1031 », la langue de base en premier).
$modele = [DssMsi]::LireModele($Base)
$plateforme, $langueBase = $modele.Split(';')
$langueBase = ($langueBase.Split(',') | Where-Object { $_ -and $_ -ne '0' } | Select-Object -First 1)
$nouveau = "$plateforme;" + ((@($langueBase) + @($Langues.Keys | Sort-Object)) -join ',')
[DssMsi]::EcrireModele($Base, $nouveau)
Write-Host "Template : $modele -> $([DssMsi]::LireModele($Base))"

Remove-Item $travail -Recurse -Force
