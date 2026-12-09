/*
DT-1052 - Patch de recette d'OWT_HISTOGL, sans HISTO_GL V4 (arrêtés du 31/07 au 31/10/2026)

Seules les valeurs perdues par la migration sont reconstruites : prêt, affaire, type d'entité, code tiers.
Les écritures, les montants et les comptes ne sont pas modifiés.
  - Prêt et affaire : NULL => '-NA-' (inverse de la règle de migration « Si '-NA-' mettre null »),
    sauf là où la balance V4 (MWLBAL_AUX_PPD) montre une ligne vide => ''.
  - Type d'entité : NULL => '' là où la balance V4 montre une ligne d'axe T sans tiers.
La balance V4 sert seulement à choisir entre deux valeurs : vide ou '-NA-', vide ou NULL. Une écriture est retenue
quand le mouvement du mois de la ligne V4 est égal à la somme des écritures candidates, ou à une seule d'entre elles.
Les cas non tranchés sont listés à l'étape 5.

Adapter dwh.dbo et DWH_FINANCE.dbo à l'environnement.
*/

set nocount on;

declare @DEBUT varchar(8) = '20260731';
declare @FIN   varchar(8) = '20261031';

drop table if exists #E;
drop table if exists #CIBLE_PA;
drop table if exists #CAND_PA;
drop table if exists #RETENU_PA;
drop table if exists #CIBLE_T;
drop table if exists #CAND_T;
drop table if exists #RETENU_T;


/* 1. Écritures du périmètre de la balance : comptes SCC axe 2 (P et T) et SCT axe C */

select H.ID,
       H.SOCIETE,
       left(H.SOCIETE, 3) as ACTIVITE,
       H.CODEPER,
       H.COMPTE,
       H.SENS,
       H.MONTANT,
       H.AFFAIRE, H.PRET, H.TYPEENTITE, H.CODETIERS,
       cast(H.AFFAIRE as varchar(100))    as AFFAIRE_N,
       cast(H.PRET as varchar(100))       as PRET_N,
       cast(H.TYPEENTITE as varchar(100)) as TYPEENTITE_N,
       cast(H.CODETIERS as varchar(100))  as CODETIERS_N
into #E
from dwh.dbo.OWT_HISTOGL H
where H.CODEPER between @DEBUT and @FIN
  and H.FL_VER_CRT = 1
  and H.FL_SUP = 0
  and (   (left(H.SOCIETE, 3) = 'SCC'
           and H.COMPTE in ('29120001','29120002','29120003','29120004','29120005','29120010',
                            '38895100','38895200','38895300','53105000','53112000','53114000',
                            '60990003','70280000','53106000','53112100','53114100',
                            '99000199','99000299','a00011','a00012','a00061','c00011','c00012',
                            'd00011','d00012','d00013','d00014','e00001','e00002','n00011'))
       or (left(H.SOCIETE, 3) = 'SCT' and H.COMPTE in ('36169710','36169700')) );


/* 2. Prêt et affaire : lignes vides de la balance V4 */

select T.*, row_number() over (order by T.SOCIETE, T.CODEPER, T.COMPTE, T.AXE, T.AFFAIRE_V4, T.PRET_V4, T.SENS) as NO_CIBLE
into #CIBLE_PA
from (
    select cast(P.CD_STE_CLI_CTX as varchar(100)) collate French_CI_AS as SOCIETE,
           convert(varchar(8), P.DT_PER) collate French_CI_AS             as CODEPER,
           cast(P.CD_COMPTE as varchar(100)) collate French_CI_AS         as COMPTE,
           cast(P.CD_TYP_AXE as varchar(10)) collate French_CI_AS         as AXE,
           isnull(rtrim(P.CD_AFR_CTX), '') collate French_CI_AS           as AFFAIRE_V4,
           isnull(rtrim(P.CD_CRC_CTX), '') collate French_CI_AS           as PRET_V4,
           S.SENS collate French_CI_AS                                    as SENS,
           S.CIBLE
    from DWH_FINANCE.dbo.MWLBAL_AUX_PPD P
    cross apply (values ('D', P.MT_DEBIT_MEN), ('C', P.MT_CREDIT_MEN)) S (SENS, CIBLE)
    where P.DT_PER between cast(@DEBUT as numeric(8, 0)) and cast(@FIN as numeric(8, 0))
      and S.CIBLE <> 0
      and (   (P.CD_TYP_AXE = 'P' and isnull(rtrim(P.CD_CRC_CTX), '') = '')
           or (P.CD_TYP_AXE = 'C' and (isnull(rtrim(P.CD_AFR_CTX), '') = '' or isnull(rtrim(P.CD_CRC_CTX), '') = '')) )
) T;

select C.NO_CIBLE, C.CIBLE, E.ID, E.MONTANT
into #CAND_PA
from #CIBLE_PA C
inner join #E E
        on E.SOCIETE = C.SOCIETE and E.CODEPER = C.CODEPER and E.COMPTE = C.COMPTE and E.SENS = C.SENS
       and (   (C.AXE = 'P' and E.ACTIVITE = 'SCC' and E.PRET is null)
            or (C.AXE = 'C' and E.ACTIVITE = 'SCT'
                and ((C.AFFAIRE_V4 in ('', '-NA-') and E.AFFAIRE is null) or E.AFFAIRE = C.AFFAIRE_V4)
                and ((C.PRET_V4 in ('', '-NA-') and E.PRET is null) or E.PRET = C.PRET_V4)) );

with G as (
    select NO_CIBLE, max(CIBLE) as CIBLE, round(sum(MONTANT), 2) as TOTAL,
           sum(case when MONTANT = CIBLE then 1 else 0 end) as NB_EGAL
    from #CAND_PA
    group by NO_CIBLE
)
select K.NO_CIBLE, K.ID
into #RETENU_PA
from #CAND_PA K
inner join G on G.NO_CIBLE = K.NO_CIBLE
where G.TOTAL = G.CIBLE
   or (G.TOTAL <> G.CIBLE and G.NB_EGAL = 1 and K.MONTANT = K.CIBLE);

update E
set E.PRET_N    = case when C.PRET_V4 = '' then '' else E.PRET_N end,
    E.AFFAIRE_N = case when C.AXE = 'C' and C.AFFAIRE_V4 = '' then '' else E.AFFAIRE_N end
from #E E
inner join #RETENU_PA R on R.ID = E.ID
inner join #CIBLE_PA C on C.NO_CIBLE = R.NO_CIBLE;

update #E set PRET_N = '-NA-' where PRET_N is null;
update #E set AFFAIRE_N = '-NA-' where AFFAIRE_N is null and ACTIVITE = 'SCT';


/* 3. Type d'entité : lignes d'axe T sans tiers de la balance V4 (SCC axe 2) */

select T.*, row_number() over (order by T.SOCIETE, T.CODEPER, T.COMPTE, T.PRET_V4, T.SENS) as NO_CIBLE
into #CIBLE_T
from (
    select cast(P.CD_STE_CLI_CTX as varchar(100)) collate French_CI_AS as SOCIETE,
           convert(varchar(8), P.DT_PER) collate French_CI_AS             as CODEPER,
           cast(P.CD_COMPTE as varchar(100)) collate French_CI_AS         as COMPTE,
           isnull(rtrim(P.CD_CRC_CTX), '') collate French_CI_AS           as PRET_V4,
           S.SENS collate French_CI_AS                                    as SENS,
           S.CIBLE
    from DWH_FINANCE.dbo.MWLBAL_AUX_PPD P
    cross apply (values ('D', P.MT_DEBIT_MEN), ('C', P.MT_CREDIT_MEN)) S (SENS, CIBLE)
    where P.DT_PER between cast(@DEBUT as numeric(8, 0)) and cast(@FIN as numeric(8, 0))
      and S.CIBLE <> 0
      and P.CD_TYP_AXE = 'T'
      and left(P.CD_STE_CLI_CTX, 3) = 'SCC'
      and isnull(rtrim(P.CD_TYP_TIERS), '') = ''
      and isnull(rtrim(P.CD_TIERS), '') = ''
) T;

select C.NO_CIBLE, C.CIBLE, E.ID, E.MONTANT
into #CAND_T
from #CIBLE_T C
inner join #E E
        on E.SOCIETE = C.SOCIETE and E.CODEPER = C.CODEPER and E.COMPTE = C.COMPTE and E.SENS = C.SENS
       and E.ACTIVITE = 'SCC'
       and E.TYPEENTITE is null
       and E.CODETIERS is null
       and E.PRET_N = C.PRET_V4;

with G as (
    select NO_CIBLE, max(CIBLE) as CIBLE, round(sum(MONTANT), 2) as TOTAL,
           sum(case when MONTANT = CIBLE then 1 else 0 end) as NB_EGAL
    from #CAND_T
    group by NO_CIBLE
)
select K.NO_CIBLE, K.ID
into #RETENU_T
from #CAND_T K
inner join G on G.NO_CIBLE = K.NO_CIBLE
where G.TOTAL = G.CIBLE
   or (G.TOTAL <> G.CIBLE and G.NB_EGAL = 1 and K.MONTANT = K.CIBLE);

update E
set E.TYPEENTITE_N = '',
    E.CODETIERS_N  = ''
from #E E
inner join #RETENU_T R on R.ID = E.ID;


/* 4. Bilan des cibles. Attendu : NB_NON_TRANCHEES = 0 et NB_ECRITURES_EN_DOUBLE = 0. */

select 'Prêt / affaire vides' as REGLE,
       (select count(*) from #CIBLE_PA)                                                   as NB_CIBLES,
       (select count(distinct NO_CIBLE) from #RETENU_PA)                                  as NB_TRANCHEES,
       (select count(*) from #CIBLE_PA where NO_CIBLE not in (select NO_CIBLE from #RETENU_PA)) as NB_NON_TRANCHEES,
       (select count(*) from (select ID from #RETENU_PA group by ID having count(*) > 1) X) as NB_ECRITURES_EN_DOUBLE
union all
select 'Axe T sans tiers',
       (select count(*) from #CIBLE_T),
       (select count(distinct NO_CIBLE) from #RETENU_T),
       (select count(*) from #CIBLE_T where NO_CIBLE not in (select NO_CIBLE from #RETENU_T)),
       (select count(*) from (select ID from #RETENU_T group by ID having count(*) > 1) X);


/* 5. Cibles non tranchées, à examiner avant la correction : la ligne V4 et ses écritures candidates */

select 'Prêt / affaire vides' as REGLE, C.SOCIETE, C.CODEPER, C.COMPTE, C.AXE, C.AFFAIRE_V4, C.PRET_V4, C.SENS, C.CIBLE,
       K.ID, K.MONTANT
from #CIBLE_PA C
left join #CAND_PA K on K.NO_CIBLE = C.NO_CIBLE
where C.NO_CIBLE not in (select NO_CIBLE from #RETENU_PA)
union all
select 'Axe T sans tiers', C.SOCIETE, C.CODEPER, C.COMPTE, 'T', '', C.PRET_V4, C.SENS, C.CIBLE,
       K.ID, K.MONTANT
from #CIBLE_T C
left join #CAND_T K on K.NO_CIBLE = C.NO_CIBLE
where C.NO_CIBLE not in (select NO_CIBLE from #RETENU_T)
order by 1, 2, 3, 4, 6, 7, 8;


/* 6. Sauvegarde des écritures qui vont être modifiées */

drop table if exists dwh.dbo.OWT_HISTOGL_SAV_DT1052;

select H.*
into dwh.dbo.OWT_HISTOGL_SAV_DT1052
from dwh.dbo.OWT_HISTOGL H
inner join #E E on E.ID = H.ID
where H.FL_VER_CRT = 1
  and H.FL_SUP = 0
  and exists (select E.AFFAIRE, E.PRET, E.TYPEENTITE, E.CODETIERS
              except
              select E.AFFAIRE_N, E.PRET_N, E.TYPEENTITE_N, E.CODETIERS_N);


/* 7. Correction de OWT_HISTOGL. Valider par commit, sinon rollback. */

begin transaction;

update H
set H.AFFAIRE    = E.AFFAIRE_N,
    H.PRET       = E.PRET_N,
    H.TYPEENTITE = E.TYPEENTITE_N,
    H.CODETIERS  = E.CODETIERS_N
from dwh.dbo.OWT_HISTOGL H
inner join #E E on E.ID = H.ID
where H.FL_VER_CRT = 1
  and H.FL_SUP = 0
  and exists (select E.AFFAIRE, E.PRET, E.TYPEENTITE, E.CODETIERS
              except
              select E.AFFAIRE_N, E.PRET_N, E.TYPEENTITE_N, E.CODETIERS_N);

select @@rowcount as NB_ECRITURES_CORRIGEES;

-- commit transaction;
-- rollback transaction;


/* 8. Contrôles avant de relancer le scénario */

-- 8.1 Le point de départ doit être identique à la V4. Attendu : 0.
select count(*) as ECARTS_30_06
from (select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
             MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
             MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
      from DWH_FINANCE.dbo.MWLBAL_AUX where DT_PER = 20260630
      except
      select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
             MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
             MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
      from DWH_FINANCE.dbo.MWLBAL_AUX_PPD where DT_PER = 20260630) X;

-- 8.2 Le scénario doit recalculer 4 mois : DA_DEB_DEL_TRT doit dater de moins de 4 mois.
select LB_NOM_SCN_SUN, DA_DEB_DEL_TRT, datediff(month, DA_DEB_DEL_TRT, getdate()) as NB_MOIS_ECOULES
from dbo.PWTTRE
where LB_NOM_SCN_SUN = 'IWM_LIGIS_ALIM_FINANCE_DWH';


/* 9. Après la relance : comparaison avec la V4. Attendu : 0. */

select count(*) as NB_LIGNES_EN_ECART
from ((select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
              MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
              MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
       from DWH_FINANCE.dbo.MWLBAL_AUX where DT_PER between 20260731 and 20261031
       except
       select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
              MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
              MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
       from DWH_FINANCE.dbo.MWLBAL_AUX_PPD where DT_PER between 20260731 and 20261031)
      union all
      (select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
              MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
              MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
       from DWH_FINANCE.dbo.MWLBAL_AUX_PPD where DT_PER between 20260731 and 20261031
       except
       select CD_STE_CLI_CTX, DT_PER, CD_COMPTE, CD_TYP_AXE, CD_AFR_CTX, CD_CRC_CTX, CD_TYP_TIERS, CD_TIERS,
              MT_DEBIT_SLD_DEB, MT_CREDIT_SLD_DEB, MT_DEBIT_SLD_FIN, MT_CREDIT_SLD_FIN,
              MT_DEBIT_MEN, MT_CREDIT_MEN, MT_DEBIT_ANN, MT_CREDIT_ANN
       from DWH_FINANCE.dbo.MWLBAL_AUX where DT_PER between 20260731 and 20261031)) X;


/* Retour arrière : remet les valeurs migrées à partir de la sauvegarde

update H
set H.AFFAIRE    = S.AFFAIRE,
    H.PRET       = S.PRET,
    H.TYPEENTITE = S.TYPEENTITE,
    H.CODETIERS  = S.CODETIERS
from dwh.dbo.OWT_HISTOGL H
inner join dwh.dbo.OWT_HISTOGL_SAV_DT1052 S on S.ID = H.ID
where H.FL_VER_CRT = 1
  and H.FL_SUP = 0;
*/
