-- ============================================================
-- 鲜到 · 学生宿舍水果团购平台
-- 文件：sql/init.sql
-- 用途：本地开发/测试数据库初始化（可重复执行）
-- 目标数据库：xiandao_dev
-- 适配版本：MySQL 8.0+（本地验证：MySQL 9.3.0）
-- 注意：本脚本会 DROP 并重建所有业务表，只能用于本地开发/测试库，
--      禁止在生产库或包含重要数据的数据库上执行。
-- 本地测试账号（8 个）：统一密码 XianDao@Dev2026
-- 密码只以 BCrypt 哈希保存；测试账号仅限本地开发测试，禁止生产使用。
-- 执行方式：mysql -u root -p --default-character-set=utf8mb4 < sql/init.sql
-- 也可以使用 DBeaver / Navicat / IDEA 的 SQL 编辑器执行。
-- ============================================================

SET NAMES utf8mb4;
SET time_zone = '+00:00';

CREATE DATABASE IF NOT EXISTS `xiandao_dev`
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

USE `xiandao_dev`;

-- ============================================================
-- 清理旧表（外键临时关闭；重复执行本脚本会恢复到初始状态）
-- ============================================================
SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS `stock_logs`;
DROP TABLE IF EXISTS `scrap_records`;
DROP TABLE IF EXISTS `delivery_tasks`;
DROP TABLE IF EXISTS `verification_records`;
DROP TABLE IF EXISTS `refund_items`;
DROP TABLE IF EXISTS `refunds`;
DROP TABLE IF EXISTS `after_sales_evidences`;
DROP TABLE IF EXISTS `after_sales_items`;
DROP TABLE IF EXISTS `after_sales`;
DROP TABLE IF EXISTS `payments`;
DROP TABLE IF EXISTS `order_items`;
DROP TABLE IF EXISTS `orders`;
DROP TABLE IF EXISTS `session_items`;
DROP TABLE IF EXISTS `session_delay_events`;
DROP TABLE IF EXISTS `session_delay_rules`;
DROP TABLE IF EXISTS `group_sessions`;
DROP TABLE IF EXISTS `system_settings`;
DROP TABLE IF EXISTS `rule_versions`;
DROP TABLE IF EXISTS `products`;
DROP TABLE IF EXISTS `product_categories`;
DROP TABLE IF EXISTS `pickup_points`;
DROP TABLE IF EXISTS `buildings`;
DROP TABLE IF EXISTS `delivery_fee_tiers`;
DROP TABLE IF EXISTS `campuses`;
DROP TABLE IF EXISTS `audit_logs`;
DROP TABLE IF EXISTS `user_roles`;
DROP TABLE IF EXISTS `users`;
DROP TABLE IF EXISTS `roles`;

SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================
-- 1. 账号、角色与审计
-- ============================================================
CREATE TABLE `roles` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `code` VARCHAR(32) NOT NULL COMMENT '角色编码：BUYER、LEADER、PURCHASER、DELIVERER、VERIFIER、AFTERSALES、OWNER',
  `name` VARCHAR(50) NOT NULL COMMENT '角色名称',
  `description` VARCHAR(200) DEFAULT NULL COMMENT '角色说明',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_roles_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='角色字典表';

CREATE TABLE `users` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `username` VARCHAR(50) NOT NULL COMMENT '登录名',
  `password_hash` VARCHAR(100) NOT NULL COMMENT 'BCrypt 密码哈希，不存明文',
  `nickname` VARCHAR(50) NOT NULL COMMENT '展示名称',
  `phone` VARCHAR(20) DEFAULT NULL COMMENT '联系电话（唯一，可为空）',
  `status` VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' COMMENT '状态：ACTIVE、DISABLED',
  `last_login_at` DATETIME(3) DEFAULT NULL COMMENT '最后登录时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_users_username` (`username`),
  UNIQUE KEY `uk_users_phone` (`phone`),
  KEY `idx_users_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户账号表（买家与运营人员）';

CREATE TABLE `user_roles` (
  `user_id` BIGINT NOT NULL COMMENT '用户 ID',
  `role_id` BIGINT NOT NULL COMMENT '角色 ID',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`user_id`, `role_id`),
  KEY `idx_user_roles_role` (`role_id`),
  CONSTRAINT `fk_user_roles_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_user_roles_role` FOREIGN KEY (`role_id`) REFERENCES `roles` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户与角色关联表';

CREATE TABLE `audit_logs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `operator_user_id` BIGINT DEFAULT NULL COMMENT '操作人；系统任务为空',
  `operator_role_code` VARCHAR(32) DEFAULT NULL COMMENT '操作时的角色编码快照',
  `action` VARCHAR(64) NOT NULL COMMENT '动作编码',
  `target_type` VARCHAR(64) NOT NULL COMMENT '对象类型',
  `target_id` VARCHAR(64) DEFAULT NULL COMMENT '对象业务号或 ID',
  `before_json` JSON DEFAULT NULL COMMENT '变更前快照（脱敏）',
  `after_json` JSON DEFAULT NULL COMMENT '变更后快照（脱敏）',
  `reason` VARCHAR(500) DEFAULT NULL COMMENT '原因或备注',
  `trace_id` VARCHAR(64) DEFAULT NULL COMMENT '请求追踪号',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  KEY `idx_audit_target` (`target_type`, `target_id`),
  KEY `idx_audit_operator_time` (`operator_user_id`, `created_at`),
  KEY `idx_audit_action_time` (`action`, `created_at`),
  CONSTRAINT `fk_audit_operator` FOREIGN KEY (`operator_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='敏感操作审计日志（只追加）';

-- ============================================================
-- 2. 校区、配送、自提与商品基础数据
-- ============================================================
CREATE TABLE `campuses` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `code` VARCHAR(32) NOT NULL COMMENT '校区编码',
  `name` VARCHAR(80) NOT NULL COMMENT '校区名称',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用：1 启用，0 停用',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_campuses_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='校区表（本期仅启用本校当前校区）';

CREATE TABLE `delivery_fee_tiers` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `campus_id` BIGINT NOT NULL COMMENT '所属校区',
  `code` VARCHAR(32) NOT NULL COMMENT '距离档位编码（校区内唯一）',
  `name` VARCHAR(50) NOT NULL COMMENT '距离档位名称',
  `fee_amount` DECIMAL(10,2) NOT NULL COMMENT '配送费（元）',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_fee_tiers_campus_code` (`campus_id`, `code`),
  CONSTRAINT `ck_fee_tiers_fee` CHECK (`fee_amount` >= 0),
  CONSTRAINT `fk_fee_tiers_campus` FOREIGN KEY (`campus_id`) REFERENCES `campuses` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='配送距离档位与费用表';

CREATE TABLE `buildings` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `campus_id` BIGINT NOT NULL COMMENT '所属校区',
  `name` VARCHAR(80) NOT NULL COMMENT '楼栋名称（校区内唯一）',
  `fee_tier_id` BIGINT NOT NULL COMMENT '所属配送距离档位',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_buildings_campus_name` (`campus_id`, `name`),
  KEY `idx_buildings_fee_tier` (`fee_tier_id`),
  CONSTRAINT `fk_buildings_campus` FOREIGN KEY (`campus_id`) REFERENCES `campuses` (`id`),
  CONSTRAINT `fk_buildings_fee_tier` FOREIGN KEY (`fee_tier_id`) REFERENCES `delivery_fee_tiers` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='可配送宿舍楼栋表';

CREATE TABLE `pickup_points` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `campus_id` BIGINT NOT NULL COMMENT '所属校区',
  `name` VARCHAR(80) NOT NULL COMMENT '自提点名称（校区内唯一）',
  `address` VARCHAR(255) NOT NULL COMMENT '自提点地址',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_pickup_points_campus_name` (`campus_id`, `name`),
  CONSTRAINT `fk_pickup_points_campus` FOREIGN KEY (`campus_id`) REFERENCES `campuses` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='自提点表';

CREATE TABLE `product_categories` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `code` VARCHAR(32) NOT NULL COMMENT '分类编码',
  `name` VARCHAR(50) NOT NULL COMMENT '分类名称',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_product_categories_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='商品分类表';

CREATE TABLE `products` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `category_id` BIGINT NOT NULL COMMENT '商品分类',
  `code` VARCHAR(50) NOT NULL COMMENT '商品编码',
  `name` VARCHAR(80) NOT NULL COMMENT '商品名称',
  `spec` VARCHAR(80) NOT NULL COMMENT '规格说明，如按斤称重或约 300g/份',
  `unit` VARCHAR(16) NOT NULL COMMENT '售卖单位：JIN、PORTION',
  `image_url` VARCHAR(500) DEFAULT NULL COMMENT '商品图片 URL',
  `description` VARCHAR(500) DEFAULT NULL COMMENT '商品描述',
  `status` VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' COMMENT '状态：ACTIVE、INACTIVE',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_products_code` (`code`),
  KEY `idx_products_category_status` (`category_id`, `status`),
  CONSTRAINT `ck_products_unit` CHECK (`unit` IN ('JIN', 'PORTION')),
  CONSTRAINT `fk_products_category` FOREIGN KEY (`category_id`) REFERENCES `product_categories` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='商品主数据表（每日价格配置在场次商品表）';

CREATE TABLE `rule_versions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `version_no` VARCHAR(32) NOT NULL COMMENT '规则版本号',
  `title` VARCHAR(120) NOT NULL COMMENT '规则标题',
  `content_markdown` MEDIUMTEXT NOT NULL COMMENT '规则正文（Markdown）',
  `status` VARCHAR(16) NOT NULL DEFAULT 'DRAFT' COMMENT '状态：DRAFT、PUBLISHED、ARCHIVED',
  `effective_at` DATETIME(3) DEFAULT NULL COMMENT '生效时间（UTC）',
  `created_by_user_id` BIGINT NOT NULL COMMENT '创建人',
  `published_by_user_id` BIGINT DEFAULT NULL COMMENT '发布人',
  `published_at` DATETIME(3) DEFAULT NULL COMMENT '发布时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_rule_versions_version_no` (`version_no`),
  KEY `idx_rule_versions_status_effective` (`status`, `effective_at`),
  CONSTRAINT `fk_rule_versions_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_rule_versions_published_by` FOREIGN KEY (`published_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='交易与售后规则版本表';

CREATE TABLE `system_settings` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `setting_key` VARCHAR(100) NOT NULL COMMENT '配置键',
  `setting_value` VARCHAR(500) NOT NULL COMMENT '配置值（统一存储为字符串）',
  `value_type` VARCHAR(16) NOT NULL COMMENT '值类型：INT、DECIMAL、BOOL、STRING、JSON',
  `description` VARCHAR(300) DEFAULT NULL COMMENT '配置说明',
  `updated_by_user_id` BIGINT DEFAULT NULL COMMENT '最后修改人',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_system_settings_key` (`setting_key`),
  CONSTRAINT `fk_system_settings_updated_by` FOREIGN KEY (`updated_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统级可调参数表';

-- ============================================================
-- 3. 团购场次、延期规则、场次商品与库存
-- ============================================================
CREATE TABLE `group_sessions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `session_no` VARCHAR(32) NOT NULL COMMENT '场次业务号',
  `campus_id` BIGINT NOT NULL COMMENT '所属校区',
  `title` VARCHAR(120) DEFAULT NULL COMMENT '场次标题',
  `sales_date` DATE NOT NULL COMMENT 'D 日销售日期（Asia/Shanghai）',
  `fulfillment_date` DATE NOT NULL COMMENT 'F 日履约日期（Asia/Shanghai）',
  `status` VARCHAR(32) NOT NULL DEFAULT 'DRAFT' COMMENT '状态：DRAFT、OPEN、DELAY_REQUIRED、AWAITING_FULFILLMENT、FULFILLING、ENDED、CANCELLED',
  `order_open_at` DATETIME(3) NOT NULL COMMENT '开团时间（UTC）',
  `cutoff_at` DATETIME(3) NOT NULL COMMENT '当前有效截单时间（UTC）',
  `arrival_at` DATETIME(3) NOT NULL COMMENT '到货分拣时间（UTC）',
  `pickup_start_at` DATETIME(3) NOT NULL COMMENT '领取/配送开始时间（UTC）',
  `pickup_end_at` DATETIME(3) NOT NULL COMMENT '原定领取截止时间（UTC）',
  `min_buyer_count` INT NOT NULL COMMENT '起团人数（去重已支付买家账号数）',
  `delay_round` INT NOT NULL DEFAULT 0 COMMENT '已发生延期轮次',
  `published_at` DATETIME(3) DEFAULT NULL COMMENT '发布时间（UTC）',
  `ended_at` DATETIME(3) DEFAULT NULL COMMENT '结束时间（UTC）',
  `created_by_user_id` BIGINT NOT NULL COMMENT '创建人',
  `version` INT NOT NULL DEFAULT 0 COMMENT '乐观锁版本',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_group_sessions_no` (`session_no`),
  KEY `idx_group_sessions_status_date` (`status`, `sales_date`),
  KEY `idx_group_sessions_campus_date` (`campus_id`, `sales_date`),
  KEY `idx_group_sessions_cutoff` (`cutoff_at`),
  KEY `idx_group_sessions_arrival` (`arrival_at`),
  CONSTRAINT `ck_group_sessions_min_buyers` CHECK (`min_buyer_count` >= 1),
  CONSTRAINT `fk_group_sessions_campus` FOREIGN KEY (`campus_id`) REFERENCES `campuses` (`id`),
  CONSTRAINT `fk_group_sessions_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='每日团购场次表';

CREATE TABLE `session_delay_rules` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `session_id` BIGINT NOT NULL COMMENT '所属场次',
  `extension_mode` VARCHAR(32) NOT NULL COMMENT '延期方式：EXTEND_SALE、SHIFT_FULFILLMENT_ONLY',
  `continue_accepting_orders` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '延期期间是否继续接单',
  `allow_buyer_refund` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '延期期间买家能否整单退款',
  `max_rounds` INT DEFAULT NULL COMMENT '最多延期轮次（与最晚截单时间至少设置一个）',
  `latest_cutoff_at` DATETIME(3) DEFAULT NULL COMMENT '最晚截单时间（UTC）',
  `on_max_unmet` VARCHAR(32) NOT NULL COMMENT '达到最大延期仍未达标：CONTINUE_EXTENSION、CANCEL_SESSION_REFUND',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_delay_rules_session` (`session_id`),
  CONSTRAINT `ck_delay_rules_max_rounds` CHECK (`max_rounds` IS NULL OR `max_rounds` >= 0),
  CONSTRAINT `ck_delay_rules_limit` CHECK (`max_rounds` IS NOT NULL OR `latest_cutoff_at` IS NOT NULL),
  CONSTRAINT `fk_delay_rules_session` FOREIGN KEY (`session_id`) REFERENCES `group_sessions` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='场次延期规则表（每场一条）';

CREATE TABLE `session_delay_events` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `session_id` BIGINT NOT NULL COMMENT '所属场次',
  `round_no` INT NOT NULL COMMENT '延期轮次',
  `extension_mode` VARCHAR(32) NOT NULL COMMENT '本轮延期方式',
  `continue_accepting_orders` TINYINT(1) NOT NULL COMMENT '本轮是否继续接单',
  `allow_buyer_refund` TINYINT(1) NOT NULL COMMENT '本轮是否允许买家退款',
  `previous_cutoff_at` DATETIME(3) NOT NULL COMMENT '延期前截单时间（UTC）',
  `new_cutoff_at` DATETIME(3) NOT NULL COMMENT '延期后截单时间（UTC）',
  `previous_fulfillment_date` DATE NOT NULL COMMENT '延期前履约日期',
  `new_fulfillment_date` DATE NOT NULL COMMENT '延期后履约日期',
  `reason` VARCHAR(500) NOT NULL COMMENT '延期原因',
  `decided_by_user_id` BIGINT NOT NULL COMMENT '决定人',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_delay_events_session_round` (`session_id`, `round_no`),
  KEY `idx_delay_events_decided_by` (`decided_by_user_id`),
  CONSTRAINT `fk_delay_events_session` FOREIGN KEY (`session_id`) REFERENCES `group_sessions` (`id`),
  CONSTRAINT `fk_delay_events_decided_by` FOREIGN KEY (`decided_by_user_id`) REFERENCES `users` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='场次实际延期轮次记录（只追加）';

CREATE TABLE `session_items` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `session_id` BIGINT NOT NULL COMMENT '所属场次',
  `product_id` BIGINT NOT NULL COMMENT '商品 ID',
  `product_name` VARCHAR(80) NOT NULL COMMENT '商品名称快照',
  `spec` VARCHAR(80) NOT NULL COMMENT '规格快照',
  `unit` VARCHAR(16) NOT NULL COMMENT '售卖单位：JIN、PORTION',
  `image_url` VARCHAR(500) DEFAULT NULL COMMENT '图片 URL 快照',
  `unit_price` DECIMAL(10,2) NOT NULL COMMENT '本场单价（元）',
  `is_special` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否特价',
  `stock_total` DECIMAL(12,3) NOT NULL COMMENT '本场库存总量',
  `stock_reserved` DECIMAL(12,3) NOT NULL DEFAULT 0.000 COMMENT '有效待支付预占数量',
  `stock_sold` DECIMAL(12,3) NOT NULL DEFAULT 0.000 COMMENT '已支付确认销量',
  `status` VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' COMMENT '状态：ACTIVE、DISABLED',
  `sort_order` INT NOT NULL DEFAULT 0 COMMENT '排序',
  `version` INT NOT NULL DEFAULT 0 COMMENT '乐观锁版本',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_session_items_session_product` (`session_id`, `product_id`),
  KEY `idx_session_items_status` (`session_id`, `status`),
  CONSTRAINT `ck_session_items_unit` CHECK (`unit` IN ('JIN', 'PORTION')),
  CONSTRAINT `ck_session_items_price` CHECK (`unit_price` >= 0),
  CONSTRAINT `ck_session_items_stock` CHECK (`stock_total` >= 0 AND `stock_reserved` >= 0 AND `stock_sold` >= 0 AND `stock_total` >= `stock_reserved` + `stock_sold`),
  CONSTRAINT `fk_session_items_session` FOREIGN KEY (`session_id`) REFERENCES `group_sessions` (`id`),
  CONSTRAINT `fk_session_items_product` FOREIGN KEY (`product_id`) REFERENCES `products` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='场次商品与库存表（库存预占防超卖核心表）';

-- ============================================================
-- 4. 订单、订单行、支付与退款
-- ============================================================
CREATE TABLE `orders` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `order_no` VARCHAR(32) NOT NULL COMMENT '对外订单号（提交时生成；支付成功进入待履约状态后才是正式订单）',
  `buyer_id` BIGINT NOT NULL COMMENT '买家用户 ID',
  `session_id` BIGINT NOT NULL COMMENT '所属团购场次',
  `rule_version_id` BIGINT NOT NULL COMMENT '下单时适用规则版本',
  `status` VARCHAR(32) NOT NULL COMMENT '状态：PENDING_PAYMENT、CLOSED_UNPAID、PAID_WAIT_FULFILL、READY_PICKUP、READY_DELIVERY、PICKED_UP、OVERDUE、SCRAPPED、CANCELLED',
  `fulfillment_type` VARCHAR(20) NOT NULL COMMENT '履约方式：SELF_PICKUP、DORM_DELIVERY',
  `pickup_point_id` BIGINT DEFAULT NULL COMMENT '自提点 ID（自提时必填）',
  `pickup_point_name` VARCHAR(80) DEFAULT NULL COMMENT '自提点名称快照',
  `building_id` BIGINT DEFAULT NULL COMMENT '配送楼栋 ID（配送时必填）',
  `building_name` VARCHAR(80) DEFAULT NULL COMMENT '配送楼栋名称快照',
  `room_no` VARCHAR(50) DEFAULT NULL COMMENT '房间号（配送时必填）',
  `recipient_name` VARCHAR(50) DEFAULT NULL COMMENT '收货人（配送时必填）',
  `recipient_phone` VARCHAR(20) DEFAULT NULL COMMENT '收货电话（配送时必填）',
  `items_amount` DECIMAL(10,2) NOT NULL COMMENT '商品金额（后端计算）',
  `delivery_fee` DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '配送费（后端计算）',
  `payable_amount` DECIMAL(10,2) NOT NULL COMMENT '应付总额（后端计算）',
  `paid_amount` DECIMAL(10,2) DEFAULT NULL COMMENT '实付金额',
  `refunded_amount` DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '已成功退款金额',
  `refund_status` VARCHAR(32) NOT NULL DEFAULT 'NONE' COMMENT '退款状态：NONE、PROCESSING、PARTIAL_REFUNDED、FULL_REFUNDED、FAILED',
  `pickup_code` VARCHAR(16) DEFAULT NULL COMMENT '提货码（支付成功后生成，唯一）',
  `pickup_code_status` VARCHAR(16) NOT NULL DEFAULT 'NOT_ISSUED' COMMENT '提货码状态：NOT_ISSUED、ACTIVE、USED、VOID',
  `idempotency_key` VARCHAR(64) DEFAULT NULL COMMENT '创建订单请求的 Idempotency-Key',
  `pay_expires_at` DATETIME(3) NOT NULL COMMENT '支付截止时间：创建+6小时与截单时间先到者（UTC）',
  `paid_at` DATETIME(3) DEFAULT NULL COMMENT '支付成功且早于截单时写入（UTC）',
  `closed_at` DATETIME(3) DEFAULT NULL COMMENT '未支付关闭时间（UTC）',
  `cancelled_at` DATETIME(3) DEFAULT NULL COMMENT '取消时间（UTC）',
  `cancel_reason` VARCHAR(500) DEFAULT NULL COMMENT '取消原因',
  `cancelled_by_user_id` BIGINT DEFAULT NULL COMMENT '取消操作人',
  `overdue_at` DATETIME(3) DEFAULT NULL COMMENT '转逾期待取的时间（UTC）',
  `retention_deadline_at` DATETIME(3) DEFAULT NULL COMMENT '最终保留截止时间（UTC，口径按 Q5 确认）',
  `scrapped_at` DATETIME(3) DEFAULT NULL COMMENT '报废标记时间（UTC）',
  `verified_at` DATETIME(3) DEFAULT NULL COMMENT '核销时间（UTC，售后 6 小时起点）',
  `version` INT NOT NULL DEFAULT 0 COMMENT '乐观锁版本',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_orders_order_no` (`order_no`),
  UNIQUE KEY `uk_orders_pickup_code` (`pickup_code`),
  UNIQUE KEY `uk_orders_buyer_idempotency` (`buyer_id`, `idempotency_key`),
  KEY `idx_orders_buyer_created` (`buyer_id`, `created_at`),
  KEY `idx_orders_session_status` (`session_id`, `status`),
  KEY `idx_orders_status_pay_expires` (`status`, `pay_expires_at`),
  KEY `idx_orders_status_overdue` (`status`, `overdue_at`),
  KEY `idx_orders_session_buyer` (`session_id`, `buyer_id`),
  CONSTRAINT `ck_orders_fulfillment` CHECK (
    (`fulfillment_type` = 'SELF_PICKUP' AND `pickup_point_id` IS NOT NULL)
    OR (`fulfillment_type` = 'DORM_DELIVERY' AND `building_id` IS NOT NULL AND `room_no` IS NOT NULL AND `recipient_name` IS NOT NULL AND `recipient_phone` IS NOT NULL)
  ),
  CONSTRAINT `ck_orders_amounts` CHECK (`items_amount` >= 0 AND `delivery_fee` >= 0 AND `payable_amount` >= 0 AND `refunded_amount` >= 0 AND (`paid_amount` IS NULL OR `paid_amount` >= 0)),
  CONSTRAINT `fk_orders_buyer` FOREIGN KEY (`buyer_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_orders_session` FOREIGN KEY (`session_id`) REFERENCES `group_sessions` (`id`),
  CONSTRAINT `fk_orders_rule_version` FOREIGN KEY (`rule_version_id`) REFERENCES `rule_versions` (`id`),
  CONSTRAINT `fk_orders_pickup_point` FOREIGN KEY (`pickup_point_id`) REFERENCES `pickup_points` (`id`),
  CONSTRAINT `fk_orders_building` FOREIGN KEY (`building_id`) REFERENCES `buildings` (`id`),
  CONSTRAINT `fk_orders_cancelled_by` FOREIGN KEY (`cancelled_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='订单表（含待支付记录，正式订单语义以 paid_at 与状态为准）';

CREATE TABLE `order_items` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `session_item_id` BIGINT NOT NULL COMMENT '场次商品 ID',
  `product_id` BIGINT NOT NULL COMMENT '商品 ID',
  `product_name` VARCHAR(80) NOT NULL COMMENT '下单时商品名称快照',
  `spec` VARCHAR(80) NOT NULL COMMENT '规格快照',
  `unit` VARCHAR(16) NOT NULL COMMENT '单位快照',
  `quantity` DECIMAL(12,3) NOT NULL COMMENT '购买数量',
  `unit_price` DECIMAL(10,2) NOT NULL COMMENT '下单时单价快照',
  `line_amount` DECIMAL(10,2) NOT NULL COMMENT '行金额',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_order_items_order_session_item` (`order_id`, `session_item_id`),
  KEY `idx_order_items_session_item` (`session_item_id`),
  KEY `idx_order_items_product` (`product_id`),
  CONSTRAINT `ck_order_items_quantity` CHECK (`quantity` > 0),
  CONSTRAINT `ck_order_items_price` CHECK (`unit_price` >= 0 AND `line_amount` >= 0),
  CONSTRAINT `fk_order_items_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_order_items_session_item` FOREIGN KEY (`session_item_id`) REFERENCES `session_items` (`id`),
  CONSTRAINT `fk_order_items_product` FOREIGN KEY (`product_id`) REFERENCES `products` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='订单商品行快照表（保存下单时名称、规格和单价）';

CREATE TABLE `payments` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `payment_no` VARCHAR(32) NOT NULL COMMENT '支付单业务号',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `channel` VARCHAR(32) NOT NULL COMMENT '支付渠道编码',
  `amount` DECIMAL(10,2) NOT NULL COMMENT '支付金额（元），应等于订单应付金额',
  `status` VARCHAR(20) NOT NULL DEFAULT 'INITIATED' COMMENT '状态：INITIATED、SUCCESS、FAILED、CLOSED',
  `channel_trade_no` VARCHAR(128) DEFAULT NULL COMMENT '渠道流水号',
  `pay_expires_at` DATETIME(3) DEFAULT NULL COMMENT '支付截止时间（UTC）',
  `paid_at` DATETIME(3) DEFAULT NULL COMMENT '渠道支付成功时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_payments_payment_no` (`payment_no`),
  UNIQUE KEY `uk_payments_channel_trade_no` (`channel`, `channel_trade_no`),
  KEY `idx_payments_order_status` (`order_id`, `status`),
  KEY `idx_payments_status_expires` (`status`, `pay_expires_at`),
  CONSTRAINT `ck_payments_amount` CHECK (`amount` > 0),
  CONSTRAINT `fk_payments_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='支付单表（渠道流水与回调幂等）';

-- ============================================================
-- 5. 售后服务
-- ============================================================
CREATE TABLE `after_sales` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `after_sales_no` VARCHAR(32) NOT NULL COMMENT '售后单业务号',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `buyer_id` BIGINT NOT NULL COMMENT '买家用户 ID',
  `status` VARCHAR(24) NOT NULL DEFAULT 'PENDING' COMMENT '状态：PENDING、NEED_EVIDENCE、PROCESSING、ESCALATED、APPROVED、REJECTED、COMPLETED',
  `reason_type` VARCHAR(32) NOT NULL COMMENT '问题类型',
  `description` VARCHAR(1000) NOT NULL COMMENT '问题说明',
  `escalated_at` DATETIME(3) DEFAULT NULL COMMENT '升级时间（UTC）',
  `escalated_by_user_id` BIGINT DEFAULT NULL COMMENT '升级操作人',
  `reviewed_by_user_id` BIGINT DEFAULT NULL COMMENT '售后处理人',
  `reviewed_at` DATETIME(3) DEFAULT NULL COMMENT '售后处理时间（UTC）',
  `review_note` VARCHAR(500) DEFAULT NULL COMMENT '售后处理意见',
  `final_reviewed_by_user_id` BIGINT DEFAULT NULL COMMENT '网站负责人',
  `final_reviewed_at` DATETIME(3) DEFAULT NULL COMMENT '最终审核时间（UTC）',
  `final_review_note` VARCHAR(500) DEFAULT NULL COMMENT '最终审核意见',
  `closed_at` DATETIME(3) DEFAULT NULL COMMENT '关闭时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_after_sales_no` (`after_sales_no`),
  KEY `idx_after_sales_order_status` (`order_id`, `status`),
  KEY `idx_after_sales_buyer_created` (`buyer_id`, `created_at`),
  KEY `idx_after_sales_status_created` (`status`, `created_at`),
  CONSTRAINT `fk_after_sales_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_after_sales_buyer` FOREIGN KEY (`buyer_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_after_sales_escalated_by` FOREIGN KEY (`escalated_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_after_sales_reviewed_by` FOREIGN KEY (`reviewed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_after_sales_final_reviewed_by` FOREIGN KEY (`final_reviewed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='售后申请主单表';

CREATE TABLE `after_sales_items` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `after_sales_id` BIGINT NOT NULL COMMENT '售后单 ID',
  `order_item_id` BIGINT NOT NULL COMMENT '订单商品行 ID',
  `choice` VARCHAR(16) NOT NULL COMMENT '处理方式：EXCHANGE、ITEM_REFUND（二选一）',
  `quantity` DECIMAL(12,3) NOT NULL COMMENT '问题商品数量快照',
  `refund_amount` DECIMAL(10,2) DEFAULT NULL COMMENT '单品退款金额（服务端计算）',
  `status` VARCHAR(16) NOT NULL DEFAULT 'PENDING' COMMENT '状态：PENDING、APPROVED、REJECTED、COMPLETED',
  `review_note` VARCHAR(500) DEFAULT NULL COMMENT '处理备注',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_after_sales_items_problem` (`after_sales_id`, `order_item_id`),
  KEY `idx_after_sales_items_order_item` (`order_item_id`),
  CONSTRAINT `ck_after_sales_items_choice` CHECK (`choice` IN ('EXCHANGE', 'ITEM_REFUND')),
  CONSTRAINT `ck_after_sales_items_qty` CHECK (`quantity` > 0),
  CONSTRAINT `ck_after_sales_items_refund` CHECK (`refund_amount` IS NULL OR `refund_amount` >= 0),
  CONSTRAINT `fk_after_sales_items_after_sales` FOREIGN KEY (`after_sales_id`) REFERENCES `after_sales` (`id`),
  CONSTRAINT `fk_after_sales_items_order_item` FOREIGN KEY (`order_item_id`) REFERENCES `order_items` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='售后问题商品及处理方式表';

CREATE TABLE `after_sales_evidences` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `after_sales_id` BIGINT NOT NULL COMMENT '售后单 ID',
  `object_key` VARCHAR(500) NOT NULL COMMENT '存储适配器私有对象 key',
  `original_name` VARCHAR(255) NOT NULL COMMENT '清洗后的原始文件名',
  `content_type` VARCHAR(100) NOT NULL COMMENT '文件 MIME 类型',
  `size_bytes` BIGINT NOT NULL COMMENT '文件字节数',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  KEY `idx_after_sales_evidences_after_sales` (`after_sales_id`),
  CONSTRAINT `fk_after_sales_evidences_after_sales` FOREIGN KEY (`after_sales_id`) REFERENCES `after_sales` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='售后证明文件元数据表（文件本体存对象存储）';

CREATE TABLE `refunds` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `refund_no` VARCHAR(32) NOT NULL COMMENT '退款单业务号',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `payment_id` BIGINT NOT NULL COMMENT '原支付单 ID',
  `after_sales_id` BIGINT DEFAULT NULL COMMENT '质量问题单品退款来源售后单',
  `source` VARCHAR(32) NOT NULL COMMENT '来源：BUYER_CANCEL、STAFF_CANCEL、SESSION_CANCEL、LATE_PAYMENT、AFTER_SALES',
  `refund_type` VARCHAR(16) NOT NULL COMMENT '退款类型：FULL_ORDER、ITEM',
  `amount` DECIMAL(10,2) NOT NULL COMMENT '退款金额（元，服务端计算）',
  `status` VARCHAR(16) NOT NULL DEFAULT 'PENDING' COMMENT '状态：PENDING、PROCESSING、SUCCESS、FAILED',
  `channel_refund_no` VARCHAR(128) DEFAULT NULL COMMENT '渠道退款流水号',
  `reason` VARCHAR(500) DEFAULT NULL COMMENT '退款原因',
  `created_by_type` VARCHAR(16) NOT NULL COMMENT '发起方类型：BUYER、STAFF、SYSTEM',
  `created_by_user_id` BIGINT DEFAULT NULL COMMENT '发起人（SYSTEM 为空）',
  `completed_at` DATETIME(3) DEFAULT NULL COMMENT '退款完成时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_refunds_refund_no` (`refund_no`),
  UNIQUE KEY `uk_refunds_channel_refund_no` (`channel_refund_no`),
  KEY `idx_refunds_order_status` (`order_id`, `status`),
  KEY `idx_refunds_status_created` (`status`, `created_at`),
  KEY `idx_refunds_after_sales` (`after_sales_id`),
  CONSTRAINT `ck_refunds_amount` CHECK (`amount` > 0),
  CONSTRAINT `fk_refunds_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_refunds_payment` FOREIGN KEY (`payment_id`) REFERENCES `payments` (`id`),
  CONSTRAINT `fk_refunds_after_sales` FOREIGN KEY (`after_sales_id`) REFERENCES `after_sales` (`id`),
  CONSTRAINT `fk_refunds_created_by` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='整单/单品退款单表';

CREATE TABLE `refund_items` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `refund_id` BIGINT NOT NULL COMMENT '退款单 ID',
  `order_item_id` BIGINT NOT NULL COMMENT '订单商品行 ID',
  `quantity` DECIMAL(12,3) NOT NULL COMMENT '本商品行退款数量快照',
  `amount` DECIMAL(10,2) NOT NULL COMMENT '本商品行退款金额',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_refund_items_refund_order_item` (`refund_id`, `order_item_id`),
  KEY `idx_refund_items_order_item` (`order_item_id`),
  CONSTRAINT `ck_refund_items_quantity` CHECK (`quantity` > 0),
  CONSTRAINT `ck_refund_items_amount` CHECK (`amount` >= 0),
  CONSTRAINT `fk_refund_items_refund` FOREIGN KEY (`refund_id`) REFERENCES `refunds` (`id`),
  CONSTRAINT `fk_refund_items_order_item` FOREIGN KEY (`order_item_id`) REFERENCES `order_items` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='退款对应的订单商品行明细表（只追加）';

-- ============================================================
-- 6. 履约：核销、配送与报废
-- ============================================================
CREATE TABLE `verification_records` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID（一个订单仅一条核销记录）',
  `method` VARCHAR(20) NOT NULL COMMENT '履约方式：SELF_PICKUP、DORM_DELIVERY',
  `verifier_user_id` BIGINT NOT NULL COMMENT '核销人员',
  `verifier_role_code` VARCHAR(32) NOT NULL COMMENT '核销时角色快照',
  `pickup_point_id` BIGINT DEFAULT NULL COMMENT '自提点 ID（自提时）',
  `building_id` BIGINT DEFAULT NULL COMMENT '配送楼栋 ID（配送时）',
  `verified_at` DATETIME(3) NOT NULL COMMENT '核销时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_verification_records_order` (`order_id`),
  KEY `idx_verification_verifier_time` (`verifier_user_id`, `verified_at`),
  KEY `idx_verification_pickup_point_time` (`pickup_point_id`, `verified_at`),
  CONSTRAINT `fk_verification_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_verification_verifier` FOREIGN KEY (`verifier_user_id`) REFERENCES `users` (`id`),
  CONSTRAINT `fk_verification_pickup_point` FOREIGN KEY (`pickup_point_id`) REFERENCES `pickup_points` (`id`),
  CONSTRAINT `fk_verification_building` FOREIGN KEY (`building_id`) REFERENCES `buildings` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='提货码核销记录表（只追加，一订单一记录）';

CREATE TABLE `delivery_tasks` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `session_id` BIGINT NOT NULL COMMENT '团购场次 ID',
  `building_id` BIGINT NOT NULL COMMENT '配送楼栋',
  `delivery_date` DATE NOT NULL COMMENT '配送日期（Asia/Shanghai 的 F 日）',
  `assigned_user_id` BIGINT DEFAULT NULL COMMENT '配送人员',
  `status` VARCHAR(32) NOT NULL DEFAULT 'PENDING' COMMENT '状态：PENDING、ASSIGNED、IN_TRANSIT、ARRIVED_PENDING_VERIFY、COMPLETED、CANCELLED',
  `assigned_at` DATETIME(3) DEFAULT NULL COMMENT '接单/分派时间（UTC）',
  `in_transit_at` DATETIME(3) DEFAULT NULL COMMENT '开始配送时间（UTC）',
  `arrived_at` DATETIME(3) DEFAULT NULL COMMENT '到达待核销时间（UTC）',
  `completed_at` DATETIME(3) DEFAULT NULL COMMENT '核销完成时间（UTC）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_delivery_tasks_order` (`order_id`),
  KEY `idx_delivery_tasks_dispatch` (`session_id`, `delivery_date`, `building_id`, `status`),
  KEY `idx_delivery_tasks_assignee` (`assigned_user_id`, `status`),
  CONSTRAINT `fk_delivery_tasks_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_delivery_tasks_session` FOREIGN KEY (`session_id`) REFERENCES `group_sessions` (`id`),
  CONSTRAINT `fk_delivery_tasks_building` FOREIGN KEY (`building_id`) REFERENCES `buildings` (`id`),
  CONSTRAINT `fk_delivery_tasks_assigned_user` FOREIGN KEY (`assigned_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='宿舍配送任务表（已送达不等于交付完成）';

CREATE TABLE `scrap_records` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `order_id` BIGINT NOT NULL COMMENT '订单 ID',
  `marked_at` DATETIME(3) NOT NULL COMMENT '系统标记报废时间（UTC）',
  `disposed_by_user_id` BIGINT DEFAULT NULL COMMENT '线下处置人员',
  `disposed_at` DATETIME(3) DEFAULT NULL COMMENT '线下处置时间（UTC）',
  `disposal_result` VARCHAR(200) DEFAULT NULL COMMENT '线下处置结果',
  `remark` VARCHAR(500) DEFAULT NULL COMMENT '备注',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  `updated_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间（UTC）',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_scrap_records_order` (`order_id`),
  CONSTRAINT `fk_scrap_records_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_scrap_records_disposed_by` FOREIGN KEY (`disposed_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='逾期报废标记与线下处置记录表';

CREATE TABLE `stock_logs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键',
  `session_item_id` BIGINT NOT NULL COMMENT '场次商品 ID',
  `order_id` BIGINT DEFAULT NULL COMMENT '关联订单（补货/调库时为空）',
  `change_type` VARCHAR(32) NOT NULL COMMENT '类型：RESERVE、CONFIRM、RELEASE、RELEASE_SOLD、INCREASE_TOTAL、DECREASE_TOTAL',
  `quantity` DECIMAL(12,3) NOT NULL COMMENT '变更数量（绝对值）',
  `available_after` DECIMAL(12,3) NOT NULL COMMENT '变更后可售库存',
  `reserved_after` DECIMAL(12,3) NOT NULL COMMENT '变更后预占库存',
  `sold_after` DECIMAL(12,3) NOT NULL COMMENT '变更后确认销量',
  `operator_user_id` BIGINT DEFAULT NULL COMMENT '操作人（系统任务为空）',
  `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间（UTC）',
  PRIMARY KEY (`id`),
  KEY `idx_stock_logs_item_time` (`session_item_id`, `created_at`),
  KEY `idx_stock_logs_order` (`order_id`),
  CONSTRAINT `ck_stock_logs_quantity` CHECK (`quantity` > 0),
  CONSTRAINT `ck_stock_logs_after` CHECK (`available_after` >= 0 AND `reserved_after` >= 0 AND `sold_after` >= 0),
  CONSTRAINT `fk_stock_logs_session_item` FOREIGN KEY (`session_item_id`) REFERENCES `session_items` (`id`),
  CONSTRAINT `fk_stock_logs_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `fk_stock_logs_operator` FOREIGN KEY (`operator_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='库存预占、确认、释放、补货与调整流水（只追加）';

-- ============================================================
-- 7. 初始测试数据（仅本地开发/测试）
-- ============================================================
START TRANSACTION;

-- 角色字典（角色编码为稳定业务值）
INSERT INTO `roles` (`id`, `code`, `name`, `description`) VALUES
  (1, 'BUYER', '学生买家', '浏览、下单、支付、查看提货码和申请售后'),
  (2, 'LEADER', '团长', '只读查看订单、买家汇总和确认范围内经营报表'),
  (3, 'PURCHASER', '采购人员', '查看采购汇总、登记采购质检、查看并打印拣货单'),
  (4, 'DELIVERER', '配送人员', '更新宿舍配送任务状态，交付环节配合核销'),
  (5, 'VERIFIER', '核销人员', '核验提货码、确认自提/配送交付'),
  (6, 'AFTERSALES', '售后服务人员', '受理售后、审核证明、处理换货或单品退款'),
  (7, 'OWNER', '网站负责人', '商品价格、场次、库存、规则、权限、售后终审及实际收款');

-- 本地测试账号：全部使用 BCrypt 哈希；明文测试密码为 XianDao@Dev2026（仅开发测试）
INSERT INTO `users` (`id`, `username`, `password_hash`, `nickname`, `phone`, `status`, `last_login_at`) VALUES
  (1, 'owner01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试负责人', '13800000001', 'ACTIVE', NULL),
  (2, 'leader01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试团长', '13800000002', 'ACTIVE', NULL),
  (3, 'buyer01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试买家一', '13800000003', 'ACTIVE', NULL),
  (4, 'buyer02', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试买家二', '13800000004', 'ACTIVE', NULL),
  (5, 'purchaser01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试采购员', '13800000005', 'ACTIVE', NULL),
  (6, 'deliverer01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试配送员', '13800000006', 'ACTIVE', NULL),
  (7, 'verifier01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试核销员', '13800000007', 'ACTIVE', NULL),
  (8, 'aftersales01', '$2a$10$rr1wzQQZe1w/xwy8fDLX2eylwAEtNWPH/RISqZG59fgUSOtQsMT9K', '测试售后员', '13800000008', 'ACTIVE', NULL);

INSERT INTO `user_roles` (`user_id`, `role_id`) VALUES
  (1, 7), (2, 2), (3, 1), (4, 1), (5, 3), (6, 4), (7, 5), (8, 6);

-- 校区、配送距离档位、楼栋和自提点
INSERT INTO `campuses` (`id`, `code`, `name`, `enabled`, `sort_order`) VALUES
  (1, 'MAIN', '本校当前校区', 1, 1);

INSERT INTO `delivery_fee_tiers` (`id`, `campus_id`, `code`, `name`, `fee_amount`, `sort_order`, `enabled`) VALUES
  (1, 1, 'NEAR', '近距离档', 2.00, 1, 1),
  (2, 1, 'FAR', '远距离档', 3.00, 2, 1);

INSERT INTO `buildings` (`id`, `campus_id`, `name`, `fee_tier_id`, `enabled`, `sort_order`) VALUES
  (1, 1, '1栋', 1, 1, 1),
  (2, 1, '2栋', 1, 1, 2),
  (3, 1, '3栋', 2, 1, 3);

INSERT INTO `pickup_points` (`id`, `campus_id`, `name`, `address`, `enabled`, `sort_order`) VALUES
  (1, 1, '一食堂门口自提点', '一食堂东门（测试地址）', 1, 1);

-- 商品分类与商品主数据（示例；正式商品由负责人在后台维护）
INSERT INTO `product_categories` (`id`, `code`, `name`, `sort_order`, `enabled`) VALUES
  (1, 'SEASONAL', '当季水果', 1, 1),
  (2, 'CUT_FRUIT', '果切', 2, 1),
  (3, 'SPECIAL', '特价水果', 3, 1);

INSERT INTO `products` (`id`, `category_id`, `code`, `name`, `spec`, `unit`, `image_url`, `description`, `status`) VALUES
  (1, 1, 'APPLE', '苹果', '按斤称重', 'JIN', NULL, '示例商品：苹果', 'ACTIVE'),
  (2, 1, 'BANANA', '香蕉', '按斤称重', 'JIN', NULL, '示例商品：香蕉', 'ACTIVE'),
  (3, 3, 'ORANGE', '橙子', '按斤称重', 'JIN', NULL, '示例商品：特价橙子', 'ACTIVE'),
  (4, 2, 'WATERMELON_CUT', '西瓜果切', '约300g/份', 'PORTION', NULL, '示例商品：西瓜果切', 'ACTIVE'),
  (5, 2, 'PINEAPPLE_CUT', '菠萝果切', '约250g/份', 'PORTION', NULL, '示例商品：菠萝果切', 'ACTIVE');

-- 规则版本（本地测试内容；正式规则由负责人在后台发布）
INSERT INTO `rule_versions` (`id`, `version_no`, `title`, `content_markdown`, `status`, `effective_at`, `created_by_user_id`, `published_by_user_id`, `published_at`) VALUES
  (1, 'v1.0-dev', '鲜到团购交易与售后规则（本地测试数据）',
   '# 鲜到团购规则（本地测试数据）\n\n1. 每日 D 日 08:00–22:00 开团，D 日 22:00 截单；D+1 日 18:00 到货分拣，19:00–22:00 自提或配送。\n2. 订单金额以服务端重算为准；支付成功且早于截单才生成正式订单和提货码。\n3. 待支付记录在创建后 6 小时与截单时间先到者关闭并释放库存；截单后买家不可取消。\n4. 起团人数、延期规则、配送范围与费用由网站负责人配置；未达起团人数按规则延期或取消。\n5. 自提和配送均须核销提货码完成交付；核销后 6 小时内可申请售后，须提交证明。\n6. 问题商品在换货与单品退款中二选一；整单取消按整单退款；不提供任意金额拆分退款。\n7. 本内容为本地测试数据，正式规则由网站负责人在后台发布；Q5 等未定口径以最终确认结果为准。',
   'PUBLISHED', UTC_TIMESTAMP(3), 1, 1, UTC_TIMESTAMP(3));

-- 系统级参数（测试值；6 小时窗口按已确认规则）
INSERT INTO `system_settings` (`id`, `setting_key`, `setting_value`, `value_type`, `description`, `updated_by_user_id`) VALUES
  (1, 'payment.unpaid_timeout_minutes', '360', 'INT', '未支付记录自动关闭时间：360 分钟', 1),
  (2, 'after_sales.window_minutes', '360', 'INT', '核销后可申请售后时间：360 分钟', 1),
  (3, 'pickup.retention_max_days', '3', 'INT', '最长保留天数上限；Q5 精确起算口径待确认', 1);

-- 动态计算一个未来的草稿场次：D=明天（北京时间），F=D+1
SET @demo_sales_date := DATE_ADD(DATE(CONVERT_TZ(UTC_TIMESTAMP(), '+00:00', '+08:00')), INTERVAL 1 DAY);
SET @demo_fulfillment_date := DATE_ADD(@demo_sales_date, INTERVAL 1 DAY);
SET @demo_order_open_at := CONVERT_TZ(TIMESTAMP(@demo_sales_date, '08:00:00'), '+08:00', '+00:00');
SET @demo_cutoff_at := CONVERT_TZ(TIMESTAMP(@demo_sales_date, '22:00:00'), '+08:00', '+00:00');
SET @demo_arrival_at := CONVERT_TZ(TIMESTAMP(@demo_fulfillment_date, '18:00:00'), '+08:00', '+00:00');
SET @demo_pickup_start_at := CONVERT_TZ(TIMESTAMP(@demo_fulfillment_date, '19:00:00'), '+08:00', '+00:00');
SET @demo_pickup_end_at := CONVERT_TZ(TIMESTAMP(@demo_fulfillment_date, '22:00:00'), '+08:00', '+00:00');
SET @demo_latest_cutoff_at := DATE_ADD(@demo_cutoff_at, INTERVAL 2 DAY);

INSERT INTO `group_sessions` (
  `id`, `session_no`, `campus_id`, `title`, `sales_date`, `fulfillment_date`, `status`,
  `order_open_at`, `cutoff_at`, `arrival_at`, `pickup_start_at`, `pickup_end_at`,
  `min_buyer_count`, `delay_round`, `published_at`, `ended_at`, `created_by_user_id`, `version`
) VALUES (
  1, CONCAT('G', DATE_FORMAT(@demo_sales_date, '%Y%m%d')), 1, '初始化测试场次（草稿）',
  @demo_sales_date, @demo_fulfillment_date, 'DRAFT',
  @demo_order_open_at, @demo_cutoff_at, @demo_arrival_at, @demo_pickup_start_at, @demo_pickup_end_at,
  5, 0, NULL, NULL, 1, 0
);

INSERT INTO `session_delay_rules` (
  `id`, `session_id`, `extension_mode`, `continue_accepting_orders`, `allow_buyer_refund`,
  `max_rounds`, `latest_cutoff_at`, `on_max_unmet`
) VALUES (
  1, 1, 'EXTEND_SALE', 1, 1, 2, @demo_latest_cutoff_at, 'CANCEL_SESSION_REFUND'
);

INSERT INTO `session_items` (
  `id`, `session_id`, `product_id`, `product_name`, `spec`, `unit`, `image_url`,
  `unit_price`, `is_special`, `stock_total`, `stock_reserved`, `stock_sold`, `status`, `sort_order`, `version`
) VALUES
  (1, 1, 1, '苹果', '按斤称重', 'JIN', NULL, 5.80, 0, 50.000, 0.000, 0.000, 'ACTIVE', 1, 0),
  (2, 1, 2, '香蕉', '按斤称重', 'JIN', NULL, 4.20, 0, 40.000, 0.000, 0.000, 'ACTIVE', 2, 0),
  (3, 1, 3, '橙子', '按斤称重', 'JIN', NULL, 6.50, 1, 30.000, 0.000, 0.000, 'ACTIVE', 3, 0),
  (4, 1, 4, '西瓜果切', '约300g/份', 'PORTION', NULL, 6.80, 0, 30.000, 0.000, 0.000, 'ACTIVE', 4, 0),
  (5, 1, 5, '菠萝果切', '约250g/份', 'PORTION', NULL, 7.50, 0, 20.000, 0.000, 0.000, 'ACTIVE', 5, 0);

-- 初始库存流水：记录草稿场次商品库存的初始建立
INSERT INTO `stock_logs` (
  `session_item_id`, `order_id`, `change_type`, `quantity`, `available_after`, `reserved_after`, `sold_after`, `operator_user_id`
) VALUES
  (1, NULL, 'INCREASE_TOTAL', 50.000, 50.000, 0.000, 0.000, 1),
  (2, NULL, 'INCREASE_TOTAL', 40.000, 40.000, 0.000, 0.000, 1),
  (3, NULL, 'INCREASE_TOTAL', 30.000, 30.000, 0.000, 0.000, 1),
  (4, NULL, 'INCREASE_TOTAL', 30.000, 30.000, 0.000, 0.000, 1),
  (5, NULL, 'INCREASE_TOTAL', 20.000, 20.000, 0.000, 0.000, 1);

COMMIT;

-- 结束：每次执行本脚本都会回到以上初始状态。
