# DT-1052 - Livraison V0.3 : alimentation de `MWLBAL_AUX` depuis les tables Ligis V5

## Principe

Aujourd'hui, Ligis V4 calcule les balances auxiliaires (`m_bala.sql`) et envoie à INEO un fichier, chargé dans `ods.MOLBAL_AUX` puis reporté dans `MWLBAL_AUX`.
Cette version remplace uniquement le fichier : INEO fait le même calcul que `m_bala.sql`, sur les tables Ligis V5, et alimente `MOLBAL_AUX`. Le report vers `MWLBAL_AUX` reste celui d'aujourd'hui.

```
Avant : HISTO_GL (V4) -> m_bala.sql -> ZI_BALANCE_AUX -> fichier -> MOLBAL_AUX -> MWLBAL_AUX
Après : OWT_HISTOGL (V5) -> IOM.MOLBAL_AUX.Calc -> MOLBAL_AUX -> MWLBAL_AUX
                    ^                                                   |
                    +---------- soldes du mois précédent ---------------+
```

## Correspondance avec `m_bala.sql`

| `m_bala.sql` | Nouveau traitement |
|---|---|
| `HISTO_GL` | `OWT_HISTOGL` (colonnes V5 : `affaire` = `HGL_CODE_CLI`, `pret` = `HGL_CODE_CNT`, `typeEntite` = `HGL_TYPE_ENT`, `codeTiers` = `HGL_CODE_ENT`) |
| `TABLEREF` n° 800 `DTJOUR` | `PITLIG_TABLEREF` n° 800 `DTJOUR` |
| `AGENDA_PERSO` `***30` | `PITLIG_AGENDA_PERSO` `***30` |
| `DECOMPTE_PARAM` n° 515 | `PITLIG_DECOMPTE_PARAM` n° 515 |
| `@nbmoisRecalcul` (4) | Variable `V_BAX_NB_MOIS_RECALCUL` (4) |
| Soldes de `ZI_BALANCE_AUX` au mois `@hgl_code_prec` | Soldes de `MWLBAL_AUX` au même mois |
| 7 insertions, report des lignes, calcul des cumuls | Mêmes règles, en une requête (sommes cumulées) |
| Écriture de `ZI_BALANCE_AUX` puis extraction en fichier | Écriture de `MOLBAL_AUX` |
| Borne `INEO_BALA` dans `TABLEREF` | Non reprise (servait à l'extraction du fichier) |
| Branche « 10 mois » et bloc « Rattrapage » | Non repris (inactifs dans le script) ; reprise par la variable |

## Contenu

| Fichier | Objet |
|---|---|
| `01_DT-1052_ODI_PROC_IOM_MOLBAL_AUX_CALC_V0_1.sql` | Texte des 2 tâches de la procédure ODI `IOM.MOLBAL_AUX.Calc.V0_1` |
| `02_DT-1052_ODI_SCENARIO_IOM_FINANCE_LIGIS_CSTIMG_V0_2.md` | Modification du package, variable, mois calculés, reprise |
| `03_DT-1052_INDEX_OWT_HISTOGL.sql` | Index de lecture sur `OWT_HISTOGL` |
| `04_DT-1052_VERIFICATIONS_PREALABLES.sql` | Requêtes qui valident les hypothèses et les sources |
| `05_DT-1052_RECETTE_ISO_LIGIS_V4.sql` | Comparaison `MOLBAL_AUX` calculé / `ZI_BALANCE_AUX` V4 |
| `06_DT-1052_SIMULATION_EQUIVALENCE_M_BALA.py` | Preuve que le calcul en sommes cumulées donne les mêmes chiffres que la boucle de `m_bala.sql` |

## Ordre de mise en œuvre

1. Exécuter `04`, puis `03`.
2. ODI : créer `IOM.MOLBAL_AUX.Calc.V0_1` à partir de `01`, la variable `V_BAX_NB_MOIS_RECALCUL`, et la version 0_2 du package selon `02`.
3. Recette BJORDAL avec `05`.

## Hypothèses et points à confirmer

- La clé sans `TYPE_ENT` est unique dans `ZI_BALANCE_AUX` (`04`, requête 1).
- Colonnes du fichier : `SLD_DEB` = solde début, `SLD_FIN` = solde fin, `MEN` = mouvement du mois, `ANN` = cumul depuis janvier (`04`, requête 2).
- `ZI_BALANCE_AUX` ne contient que les axes 2 et 3 (`04`, requête 3).
- `PITLIG_TABLEREF`, `PITLIG_AGENDA_PERSO` et `PITLIG_DECOMPTE_PARAM` sont alimentées dans le staging, au format Ligis (`04`, requête 4). La carte laisse ouverte la source du calendrier (`PITLIG_AGENDA_PERSO` ou `OWT_CALENDRIERTRAITEMENTSDATE`) : si c'est la seconde, seule la lecture de `@dtper` change.
- `dbo.LIGIS2SQL_DT` est disponible dans le catalogue `MSSQL_DWH`.
- Schémas logiques : `OWT_HISTOGL` et `MWLBAL_AUX` dans `MSSQL_DWH_FINANCE`, tables `PITLIG_*` dans `MSSQL_STAGING`.

## Bonnes pratiques

- Reprendre les règles du traitement d'origine à l'identique ; tout écart est listé et justifié (tableau de correspondance ci-dessus).
- Modifier le moins possible : une étape remplacée dans un scénario existant, le reste de la chaîne inchangé.
- Pas de nom de base en dur dans le code ODI : `getObjectName` / `getCatalogName` sur les schémas logiques.
- Toute évolution des règles de calcul se valide par la simulation `06` puis par la recette `05` avant livraison.
- Livraison versionnée, fichiers numérotés dans l'ordre de mise en œuvre et préfixés du ticket.
