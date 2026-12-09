/*====================================================================
  COMPARAISON HISTO_GL V4 / V5
  Périmètre recalculé : du 31/07/2026 au 31/10/2026

  Sources :
    - v_histo_gl_v4
    - v_histo_gl_v5

  Signature comptable utilisée :
    SOCIETE
    + CODE_PERIODE
    + COMPTE
    + SENS
    + MONTANT
    + LIBELLE

  Données comparées :
    AFFAIRE
    PRET
    TYPEENTITE
    CODETIERS
====================================================================*/

set nocount on;


/*====================================================================
  1. PARAMÈTRES DU PÉRIMÈTRE RECALCULÉ
====================================================================*/

declare @DATE_DEBUT varchar(8) = '20260731';
declare @DATE_FIN   varchar(8) = '20261031';


/*====================================================================
  2. NETTOYAGE
====================================================================*/

drop table if exists #V4;
drop table if exists #V5;

drop table if exists #V4_SIGNATURE;
drop table if exists #V5_SIGNATURE;

drop table if exists #V4_DETAIL;
drop table if exists #V5_DETAIL;

drop table if exists #ECART_SIGNATURE;
drop table if exists #ECART_DETAIL;


/*====================================================================
  3. CHARGEMENT V4
====================================================================*/

select
    cast(HGL_SOCIETE as varchar(100))
        collate French_CI_AS as SOCIETE,

    cast(HGL_CODE_PER as varchar(8))
        collate French_CI_AS as CODE_PERIODE,

    cast(HGL_COMPTE as varchar(100))
        collate French_CI_AS as COMPTE,

    cast(HGL_SENS as varchar(10))
        collate French_CI_AS as SENS,

    cast(HGL_MONTANT as decimal(38, 6)) as MONTANT,

    isnull(
        cast(HGL_LIBELLE as varchar(1000))
            collate French_CI_AS,
        '#NULL#'
    ) as LIBELLE,

    case
        when HGL_CODE_CLI is null then '#NULL#'
        when cast(HGL_CODE_CLI as varchar(1000)) = '' then '#VIDE#'
        else cast(HGL_CODE_CLI as varchar(1000))
    end collate French_CI_AS as AFFAIRE,

    case
        when HGL_CODE_CNT is null then '#NULL#'
        when cast(HGL_CODE_CNT as varchar(1000)) = '' then '#VIDE#'
        else cast(HGL_CODE_CNT as varchar(1000))
    end collate French_CI_AS as PRET,

    case
        when HGL_TYPE_ENT is null then '#NULL#'
        when cast(HGL_TYPE_ENT as varchar(1000)) = '' then '#VIDE#'
        else cast(HGL_TYPE_ENT as varchar(1000))
    end collate French_CI_AS as TYPEENTITE,

    case
        when HGL_CODE_ENT is null then '#NULL#'
        when cast(HGL_CODE_ENT as varchar(1000)) = '' then '#VIDE#'
        else cast(HGL_CODE_ENT as varchar(1000))
    end collate French_CI_AS as CODETIERS

into #V4
from v_histo_gl_v4
where HGL_CODE_PER between @DATE_DEBUT and @DATE_FIN;


/*====================================================================
  4. CHARGEMENT V5
====================================================================*/

select
    cast(SOCIETE as varchar(100))
        collate French_CI_AS as SOCIETE,

    cast(CODEPER as varchar(8))
        collate French_CI_AS as CODE_PERIODE,

    cast(COMPTE as varchar(100))
        collate French_CI_AS as COMPTE,

    cast(SENS as varchar(10))
        collate French_CI_AS as SENS,

    cast(MONTANT as decimal(38, 6)) as MONTANT,

    isnull(
        cast(LIBELLE as varchar(1000))
            collate French_CI_AS,
        '#NULL#'
    ) as LIBELLE,

    case
        when AFFAIRE is null then '#NULL#'
        when cast(AFFAIRE as varchar(1000)) = '' then '#VIDE#'
        else cast(AFFAIRE as varchar(1000))
    end collate French_CI_AS as AFFAIRE,

    case
        when PRET is null then '#NULL#'
        when cast(PRET as varchar(1000)) = '' then '#VIDE#'
        else cast(PRET as varchar(1000))
    end collate French_CI_AS as PRET,

    case
        when TYPEENTITE is null then '#NULL#'
        when cast(TYPEENTITE as varchar(1000)) = '' then '#VIDE#'
        else cast(TYPEENTITE as varchar(1000))
    end collate French_CI_AS as TYPEENTITE,

    case
        when CODETIERS is null then '#NULL#'
        when cast(CODETIERS as varchar(1000)) = '' then '#VIDE#'
        else cast(CODETIERS as varchar(1000))
    end collate French_CI_AS as CODETIERS

into #V5
from v_histo_gl_v5
where CODEPER between @DATE_DEBUT and @DATE_FIN;


/*====================================================================
  5. INDEX TEMPORAIRES
====================================================================*/

create index IX_V4_SIGNATURE
on #V4
(
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT
);

create index IX_V5_SIGNATURE
on #V5
(
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT
);


/*====================================================================
  6. CONTRÔLE DES VOLUMES DU PÉRIMÈTRE
====================================================================*/

select
    'V4' as SOURCE,
    count_big(*) as NB_LIGNES,
    count(distinct SOCIETE) as NB_SOCIETES,
    min(CODE_PERIODE) as PREMIERE_PERIODE,
    max(CODE_PERIODE) as DERNIERE_PERIODE
from #V4

union all

select
    'V5',
    count_big(*),
    count(distinct SOCIETE),
    min(CODE_PERIODE),
    max(CODE_PERIODE)
from #V5;


/*====================================================================
  7. COMPARAISON DES SIGNATURES COMPTABLES

  Cette étape vérifie si le même nombre d’écritures existe en V4
  et en V5 pour :

    société + période + compte + sens + montant + libellé
====================================================================*/

select
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    count_big(*) as NB_V4

into #V4_SIGNATURE
from #V4
group by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE;


select
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    count_big(*) as NB_V5

into #V5_SIGNATURE
from #V5
group by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE;


select
    case
        when V4.SOCIETE is null then 'V5 UNIQUEMENT'
        when V5.SOCIETE is null then 'V4 UNIQUEMENT'
        else 'QUANTITE DIFFERENTE'
    end as STATUT,

    coalesce(V4.SOCIETE, V5.SOCIETE) as SOCIETE,
    coalesce(V4.CODE_PERIODE, V5.CODE_PERIODE) as CODE_PERIODE,
    coalesce(V4.COMPTE, V5.COMPTE) as COMPTE,
    coalesce(V4.SENS, V5.SENS) as SENS,
    coalesce(V4.MONTANT, V5.MONTANT) as MONTANT,
    coalesce(V4.LIBELLE, V5.LIBELLE) as LIBELLE,

    isnull(V4.NB_V4, 0) as NB_V4,
    isnull(V5.NB_V5, 0) as NB_V5,

    isnull(V5.NB_V5, 0)
      - isnull(V4.NB_V4, 0) as ECART_NOMBRE

into #ECART_SIGNATURE
from #V4_SIGNATURE V4

full join #V5_SIGNATURE V5
    on V5.SOCIETE = V4.SOCIETE
   and V5.CODE_PERIODE = V4.CODE_PERIODE
   and V5.COMPTE = V4.COMPTE
   and V5.SENS = V4.SENS
   and V5.MONTANT = V4.MONTANT
   and V5.LIBELLE = V4.LIBELLE

where isnull(V4.NB_V4, 0)
   <> isnull(V5.NB_V5, 0);


/*====================================================================
  8. COMPARAISON DES DONNÉES MÉTIER

  Une combinaison correspond à :

    signature comptable
    + affaire
    + prêt
    + type d’entité
    + code tiers
====================================================================*/

select
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS,
    count_big(*) as NB_V4

into #V4_DETAIL
from #V4
group by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS;


select
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS,
    count_big(*) as NB_V5

into #V5_DETAIL
from #V5
group by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS;


select
    case
        when V4.SOCIETE is null then 'V5 UNIQUEMENT'
        when V5.SOCIETE is null then 'V4 UNIQUEMENT'
        else 'QUANTITE DIFFERENTE'
    end as STATUT,

    coalesce(V4.SOCIETE, V5.SOCIETE) as SOCIETE,
    coalesce(V4.CODE_PERIODE, V5.CODE_PERIODE) as CODE_PERIODE,
    coalesce(V4.COMPTE, V5.COMPTE) as COMPTE,
    coalesce(V4.SENS, V5.SENS) as SENS,
    coalesce(V4.MONTANT, V5.MONTANT) as MONTANT,
    coalesce(V4.LIBELLE, V5.LIBELLE) as LIBELLE,

    coalesce(V4.AFFAIRE, V5.AFFAIRE) as AFFAIRE,
    coalesce(V4.PRET, V5.PRET) as PRET,
    coalesce(V4.TYPEENTITE, V5.TYPEENTITE) as TYPEENTITE,
    coalesce(V4.CODETIERS, V5.CODETIERS) as CODETIERS,

    isnull(V4.NB_V4, 0) as NB_V4,
    isnull(V5.NB_V5, 0) as NB_V5,

    isnull(V5.NB_V5, 0)
      - isnull(V4.NB_V4, 0) as ECART_NOMBRE

into #ECART_DETAIL
from #V4_DETAIL V4

full join #V5_DETAIL V5
    on V5.SOCIETE = V4.SOCIETE
   and V5.CODE_PERIODE = V4.CODE_PERIODE
   and V5.COMPTE = V4.COMPTE
   and V5.SENS = V4.SENS
   and V5.MONTANT = V4.MONTANT
   and V5.LIBELLE = V4.LIBELLE
   and V5.AFFAIRE = V4.AFFAIRE
   and V5.PRET = V4.PRET
   and V5.TYPEENTITE = V4.TYPEENTITE
   and V5.CODETIERS = V4.CODETIERS

where isnull(V4.NB_V4, 0)
   <> isnull(V5.NB_V5, 0);


/*====================================================================
  9. RÉSULTAT 1
  SYNTHÈSE DES ÉCARTS DE SIGNATURE
====================================================================*/

select
    STATUT,
    count(*) as NB_SIGNATURES,
    sum(NB_V4) as NB_LIGNES_V4,
    sum(NB_V5) as NB_LIGNES_V5,
    sum(ECART_NOMBRE) as ECART_NET
from #ECART_SIGNATURE
group by STATUT
order by STATUT;


/*====================================================================
  10. RÉSULTAT 2
  DÉTAIL DES SIGNATURES ABSENTES OU EN QUANTITÉ DIFFÉRENTE
====================================================================*/

select
    STATUT,
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    NB_V4,
    NB_V5,
    ECART_NOMBRE
from #ECART_SIGNATURE
order by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE;


/*====================================================================
  11. RÉSULTAT 3
  SYNTHÈSE DES DONNÉES MÉTIER DIFFÉRENTES
====================================================================*/

select
    STATUT,
    count(*) as NB_COMBINAISONS,
    sum(NB_V4) as NB_LIGNES_V4,
    sum(NB_V5) as NB_LIGNES_V5,
    sum(ECART_NOMBRE) as ECART_NET
from #ECART_DETAIL
group by STATUT
order by STATUT;


/*====================================================================
  12. RÉSULTAT 4
  DÉTAIL DES DONNÉES MÉTIER DIFFÉRENTES
====================================================================*/

select
    STATUT,
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS,
    NB_V4,
    NB_V5,
    ECART_NOMBRE
from #ECART_DETAIL
order by
    SOCIETE,
    CODE_PERIODE,
    COMPTE,
    SENS,
    MONTANT,
    LIBELLE,
    STATUT,
    AFFAIRE,
    PRET,
    TYPEENTITE,
    CODETIERS;


/*====================================================================
  13. RÉSULTAT 5
  SYNTHÈSE PAR SOCIÉTÉ ET PÉRIODE
====================================================================*/

select
    SOCIETE,
    CODE_PERIODE,
    STATUT,
    count(*) as NB_COMBINAISONS,
    sum(NB_V4) as NB_LIGNES_V4,
    sum(NB_V5) as NB_LIGNES_V5
from #ECART_DETAIL
group by
    SOCIETE,
    CODE_PERIODE,
    STATUT
order by
    SOCIETE,
    CODE_PERIODE,
    STATUT;


/*====================================================================
  14. RÉSULTAT 6
  CONTRÔLE DES VALEURS NULL / VIDE / '-NA-'
====================================================================*/

select
    'V4' as SOURCE,
    'AFFAIRE' as COLONNE,
    AFFAIRE as VALEUR,
    count_big(*) as NB_LIGNES
from #V4
where AFFAIRE in ('#NULL#', '#VIDE#', '-NA-')
group by AFFAIRE

union all

select
    'V5',
    'AFFAIRE',
    AFFAIRE,
    count_big(*)
from #V5
where AFFAIRE in ('#NULL#', '#VIDE#', '-NA-')
group by AFFAIRE

union all

select
    'V4',
    'PRET',
    PRET,
    count_big(*)
from #V4
where PRET in ('#NULL#', '#VIDE#', '-NA-')
group by PRET

union all

select
    'V5',
    'PRET',
    PRET,
    count_big(*)
from #V5
where PRET in ('#NULL#', '#VIDE#', '-NA-')
group by PRET

union all

select
    'V4',
    'TYPEENTITE',
    TYPEENTITE,
    count_big(*)
from #V4
where TYPEENTITE in ('#NULL#', '#VIDE#')
group by TYPEENTITE

union all

select
    'V5',
    'TYPEENTITE',
    TYPEENTITE,
    count_big(*)
from #V5
where TYPEENTITE in ('#NULL#', '#VIDE#')
group by TYPEENTITE

union all

select
    'V4',
    'CODETIERS',
    CODETIERS,
    count_big(*)
from #V4
where CODETIERS in ('#NULL#', '#VIDE#')
group by CODETIERS

union all

select
    'V5',
    'CODETIERS',
    CODETIERS,
    count_big(*)
from #V5
where CODETIERS in ('#NULL#', '#VIDE#')
group by CODETIERS

order by
    COLONNE,
    SOURCE,
    VALEUR;


/*====================================================================
  15. RÉSULTAT GLOBAL
====================================================================*/

select
    case
        when exists
        (
            select 1
            from #ECART_SIGNATURE
        )
        then
            'KO - écritures absentes ou quantités différentes'

        when exists
        (
            select 1
            from #ECART_DETAIL
        )
        then
            'KO - mêmes écritures comptables, mais données métier différentes'

        else
            'OK - V4 et V5 identiques sur le périmètre recalculé'
    end as RESULTAT_GLOBAL;


/*====================================================================
  16. NETTOYAGE OPTIONNEL
====================================================================*/

/*
drop table if exists #V4;
drop table if exists #V5;
drop table if exists #V4_SIGNATURE;
drop table if exists #V5_SIGNATURE;
drop table if exists #V4_DETAIL;
drop table if exists #V5_DETAIL;
drop table if exists #ECART_SIGNATURE;
drop table if exists #ECART_DETAIL;
*/