/*
  Project: SpecVault
  Migration: 20261129063509_054_remove_redundant_taxon_dist_areas_index
  Author: Alejandro Penaloza
  Created: 2026/11/29

  Purpose:
    Remove the redundant taxon_id index. 
    The composite primary key (taxon_id, area_code) already supports lookups by taxon_id.
*/


DROP INDEX public.idx_taxon_dist_areas_taxon_id;
