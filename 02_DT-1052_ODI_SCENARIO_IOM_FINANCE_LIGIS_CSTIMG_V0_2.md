# DT-1052 - Modification du scénario `IOM_FINANCE_LIGIS_CSTIMG` (version 0_2)

## Principe

Seul le chargement de `ods.MOLBAL_AUX` change : le fichier `zbcp_zi_balance_aux` produit par Ligis V4 est remplacé par un calcul sur les tables issues de Ligis V5.
Le reste de la chaîne ne bouge pas.

| Étape actuelle | Nouvelle étape |
|---|---|
| `IOM.MOLBAL_AUX.BulkCopy.V0_1` : truncate puis `BULK INSERT` du fichier | `IOM.MOLBAL_AUX.Calc.V0_1` : truncate puis calcul (fichier `01`) |
| `IWM_FINANCE_LIGIS_ITGTRA_CHGDWH` : `MOLBAL_AUX` → `MWLBAL_AUX` | inchangé |

## Package

1. `IOR.T003.ref_inittracechgt.V0_1` : inchangé (positionne `PWTTRE.DA_DON_A_TRT`, utilisé par le calcul).
2. Déclaration de la variable `INEO.V_BAX_NB_MOIS_RECALCUL` (nouveau).
3. Étapes MOLGLI et MOLBAL_GEN : inchangées.
4. `IOM.MOLBAL_AUX.Calc.V0_1` à la place de `IOM.MOLBAL_AUX.BulkCopy.V0_1`.
5. MOLPRM, MOLREF, archivage, fin de trace (`IOR.T004`, qui reporte `DA_DON_A_TRT` dans `DA_DEB_DEL_TRT`), branche d'erreur : inchangés.

## Variable (projet INEO)

| Variable | Type | Défaut | Rôle |
|---|---|---|---|
| `INEO.V_BAX_NB_MOIS_RECALCUL` | Numérique | `2` | Nombre minimum de mois recalculés à chaque passage : le dernier mois clos et le précédent |

## Fenêtre de calcul et reprises par `PWTTRE`

Le calcul lit la ligne du scénario dans `PWTTRE` :

| Colonne | Rôle dans le calcul |
|---|---|
| `DA_DON_A_TRT` | Date des données à traiter : le dernier mois clos à cette date est la fin de la fenêtre |
| `DA_DEB_DEL_TRT` | Date du dernier traitement réussi : la fenêtre remonte au moins jusqu'au dernier mois clos à cette date |
| `DA_FIN_DEL_FOR` | Date forcée (mécanisme existant) : si renseignée, elle remplace la date batch dans `DA_DON_A_TRT` |

La fenêtre va donc du plus ancien de ces deux mois jusqu'au dernier mois clos :
- les `V_BAX_NB_MOIS_RECALCUL` derniers mois ;
- le dernier mois clos au dernier traitement réussi.

| Besoin | Action |
|---|---|
| Passage courant | Aucune : les 2 derniers mois clos sont recalculés |
| Passages manqués | Aucune : `DA_DEB_DEL_TRT` étant resté sur le dernier passage réussi, la fenêtre s'élargit seule pour rattraper les mois manquants |
| Recalculer à partir d'un mois | Avant le lancement, reculer `DA_DEB_DEL_TRT` dans le mois qui suit le premier mois à recalculer |
| Rejouer comme à une date passée | Renseigner `DA_FIN_DEL_FOR` |
| Bascule V4 → INEO | Rien à copier : `MWLBAL_AUX` contient déjà l'historique issu des fichiers V4. Le premier passage part du dernier mois chargé depuis le fichier |

Exemple de reprise à partir de juillet 2026 (lancement en novembre 2026) :

```sql
update dbo.PWTTRE
set DA_DEB_DEL_TRT = '2026-08-01'
where LB_NOM_SCN_SUN = 'IOM_FINANCE_LIGIS_CSTIMG';
-- fenêtre recalculée : juillet à octobre 2026, à partir des soldes de juin dans MWLBAL_AUX
```

Après un passage réussi, `IOR.T004` remet `DA_DEB_DEL_TRT` à la date du passage et vide `DA_FIN_DEL_FOR` : le passage suivant revient au fonctionnement courant.
La fenêtre de chaque passage est tracée dans `PWTSDC` (`DA_DON_TRT`, `DA_DEB_DEL_EXT`).

Une reprise doit commencer après le premier mois présent dans `MWLBAL_AUX`, car le calcul part des soldes du mois précédent.
Les mois postérieurs au mois de reprise sont toujours recalculés : les soldes étant chaînés, un mois corrigé modifie tous les suivants.
