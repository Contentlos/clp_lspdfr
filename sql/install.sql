CREATE TABLE IF NOT EXISTS `clp_lspdfr_officers` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `name` VARCHAR(120) NOT NULL DEFAULT 'Beamter',
  `department` VARCHAR(40) NOT NULL DEFAULT 'lspd',
  `callsign` VARCHAR(40) NULL,
  `rank_id` VARCHAR(40) NOT NULL DEFAULT 'cadet',
  `xp` INT NOT NULL DEFAULT 0,
  `total_sessions` INT NOT NULL DEFAULT 0,
  `total_callouts` INT NOT NULL DEFAULT 0,
  `total_traffic_stops` INT NOT NULL DEFAULT 0,
  `total_arrests` INT NOT NULL DEFAULT 0,
  `total_tickets` INT NOT NULL DEFAULT 0,
  `settings_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_identifier` (`identifier`),
  KEY `idx_rank` (`rank_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_sessions` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `source` INT NULL,
  `department` VARCHAR(40) NULL,
  `callsign` VARCHAR(40) NULL,
  `patrol_zone` VARCHAR(40) NULL,
  `started_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ended_at` TIMESTAMP NULL,
  `duration` INT NOT NULL DEFAULT 0,
  `status` VARCHAR(30) NOT NULL DEFAULT 'active',
  `vehicle_model` VARCHAR(80) NULL,
  `meta_json` LONGTEXT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_identifier_status` (`identifier`, `status`),
  KEY `idx_started_at` (`started_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_callouts` (
  `id` VARCHAR(80) NOT NULL,
  `identifier` VARCHAR(80) NOT NULL,
  `type` VARCHAR(80) NOT NULL,
  `title` VARCHAR(160) NOT NULL,
  `status` VARCHAR(40) NOT NULL DEFAULT 'active',
  `priority` INT NOT NULL DEFAULT 2,
  `phase` VARCHAR(80) NULL,
  `objective` VARCHAR(220) NULL,
  `zone_id` VARCHAR(80) NULL,
  `location_label` VARCHAR(120) NULL,
  `coord_x` DOUBLE NULL,
  `coord_y` DOUBLE NULL,
  `coord_z` DOUBLE NULL,
  `outcome` VARCHAR(80) NULL,
  `xp_awarded` INT NOT NULL DEFAULT 0,
  `started_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ended_at` TIMESTAMP NULL,
  `data_json` LONGTEXT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_identifier_status` (`identifier`, `status`),
  KEY `idx_type` (`type`),
  KEY `idx_created` (`started_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_callout_events` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `callout_id` VARCHAR(80) NOT NULL,
  `identifier` VARCHAR(80) NULL,
  `event_type` VARCHAR(80) NOT NULL,
  `message` VARCHAR(240) NULL,
  `data_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_callout_id` (`callout_id`),
  KEY `idx_event_type` (`event_type`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_npc_profiles` (
  `id` VARCHAR(80) NOT NULL,
  `identifier` VARCHAR(80) NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `name` VARCHAR(120) NOT NULL,
  `dob` DATE NULL,
  `license_status` VARCHAR(40) NOT NULL DEFAULT 'valid',
  `insurance_status` VARCHAR(40) NULL,
  `registration_status` VARCHAR(40) NULL,
  `behavior` VARCHAR(40) NOT NULL DEFAULT 'cooperative',
  `intoxication` INT NOT NULL DEFAULT 0,
  `nervousness` INT NOT NULL DEFAULT 0,
  `aggression` INT NOT NULL DEFAULT 0,
  `has_weapon` TINYINT(1) NOT NULL DEFAULT 0,
  `has_contraband` TINYINT(1) NOT NULL DEFAULT 0,
  `warrant_count` INT NOT NULL DEFAULT 0,
  `warrants_json` LONGTEXT NULL,
  `meta_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_name` (`name`),
  KEY `idx_callout_id` (`callout_id`),
  KEY `idx_traffic_stop_id` (`traffic_stop_id`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_vehicle_records` (
  `id` VARCHAR(80) NOT NULL,
  `identifier` VARCHAR(80) NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `plate` VARCHAR(20) NOT NULL,
  `model` VARCHAR(80) NULL,
  `owner_name` VARCHAR(120) NULL,
  `stolen` TINYINT(1) NOT NULL DEFAULT 0,
  `insurance_status` VARCHAR(40) NOT NULL DEFAULT 'valid',
  `registration_status` VARCHAR(40) NOT NULL DEFAULT 'valid',
  `flags_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_plate` (`plate`),
  KEY `idx_callout_id` (`callout_id`),
  KEY `idx_traffic_stop_id` (`traffic_stop_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_traffic_stops` (
  `id` VARCHAR(80) NOT NULL,
  `identifier` VARCHAR(80) NOT NULL,
  `callout_id` VARCHAR(80) NULL,
  `npc_profile_id` VARCHAR(80) NULL,
  `vehicle_record_id` VARCHAR(80) NULL,
  `plate` VARCHAR(20) NULL,
  `status` VARCHAR(40) NOT NULL DEFAULT 'initiated',
  `behavior` VARCHAR(40) NOT NULL DEFAULT 'cooperative',
  `outcome` VARCHAR(80) NULL,
  `coord_x` DOUBLE NULL,
  `coord_y` DOUBLE NULL,
  `coord_z` DOUBLE NULL,
  `started_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ended_at` TIMESTAMP NULL,
  `data_json` LONGTEXT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_callout_id` (`callout_id`),
  KEY `idx_plate` (`plate`),
  KEY `idx_status` (`status`),
  KEY `idx_started_at` (`started_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_tickets` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `npc_profile_id` VARCHAR(80) NULL,
  `vehicle_record_id` VARCHAR(80) NULL,
  `plate` VARCHAR(20) NULL,
  `offender_name` VARCHAR(120) NULL,
  `amount` INT NOT NULL DEFAULT 0,
  `reason` VARCHAR(160) NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_callout` (`callout_id`),
  KEY `idx_traffic_stop` (`traffic_stop_id`),
  KEY `idx_plate` (`plate`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_arrests` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `npc_profile_id` VARCHAR(80) NULL,
  `offender_name` VARCHAR(120) NULL,
  `charges_json` LONGTEXT NULL,
  `sentence` INT NOT NULL DEFAULT 0,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_callout` (`callout_id`),
  KEY `idx_traffic_stop` (`traffic_stop_id`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_evidence` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `label` VARCHAR(160) NOT NULL,
  `evidence_type` VARCHAR(60) NOT NULL DEFAULT 'notiz',
  `coord_x` DOUBLE NULL,
  `coord_y` DOUBLE NULL,
  `coord_z` DOUBLE NULL,
  `data_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_callout` (`callout_id`),
  KEY `idx_traffic_stop` (`traffic_stop_id`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_reports` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(80) NOT NULL,
  `callout_id` VARCHAR(80) NULL,
  `traffic_stop_id` VARCHAR(80) NULL,
  `title` VARCHAR(160) NOT NULL,
  `summary` TEXT NULL,
  `outcome` VARCHAR(80) NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_callout` (`callout_id`),
  KEY `idx_traffic_stop` (`traffic_stop_id`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_creator_presets` (
  `id` VARCHAR(80) NOT NULL,
  `kind` VARCHAR(60) NOT NULL,
  `label` VARCHAR(160) NOT NULL,
  `enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `data_json` LONGTEXT NOT NULL,
  `updated_by` VARCHAR(80) NULL,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_kind_enabled` (`kind`, `enabled`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_settings` (
  `setting_key` VARCHAR(120) NOT NULL,
  `setting_value` LONGTEXT NULL,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`setting_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `clp_lspdfr_audit_logs` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `source` INT NULL,
  `identifier` VARCHAR(80) NULL,
  `action` VARCHAR(120) NOT NULL,
  `target_type` VARCHAR(80) NULL,
  `target_id` VARCHAR(120) NULL,
  `data_json` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`),
  KEY `idx_action` (`action`),
  KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
