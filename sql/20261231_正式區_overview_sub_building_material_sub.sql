-- ============================================================
-- 2026-12-31  正式區：備份 + 改成與測試區相同結構
--   overview_sub           新增欄位 source_slot
--   overview_building      結構已與測試區相同，只備份、不修改
--   overview_material_sub  新增欄位 seq_old、seq2_old、floor_sort，新增索引 idx_floor_sort
-- 注意：
--   1. 請分段執行，步驟 1 每張表的兩個筆數都相同才繼續步驟 2
--   2. 本檔取代 building_integration_01_schema.sql，正式區不要再跑那一支
--   3. 本檔只改結構，不做資料轉換（seq2 改指向 overview_building 是另一支 SQL）
-- ============================================================


-- ------------------------------------------------------------
-- 步驟 1. 備份（結構、索引、資料都保留）
-- ------------------------------------------------------------
CREATE TABLE `overview_sub_bak_20261231` LIKE `overview_sub`;
INSERT INTO `overview_sub_bak_20261231` SELECT * FROM `overview_sub`;

CREATE TABLE `overview_building_bak_20261231` LIKE `overview_building`;
INSERT INTO `overview_building_bak_20261231` SELECT * FROM `overview_building`;

CREATE TABLE `overview_material_sub_bak_20261231` LIKE `overview_material_sub`;
INSERT INTO `overview_material_sub_bak_20261231` SELECT * FROM `overview_material_sub`;

-- 確認筆數：每一列的兩個數字必須相同
SELECT 'overview_sub' AS table_name,
       (SELECT COUNT(*) FROM `overview_sub`) AS src_rows,
       (SELECT COUNT(*) FROM `overview_sub_bak_20261231`) AS bak_rows
UNION ALL
SELECT 'overview_building',
       (SELECT COUNT(*) FROM `overview_building`),
       (SELECT COUNT(*) FROM `overview_building_bak_20261231`)
UNION ALL
SELECT 'overview_material_sub',
       (SELECT COUNT(*) FROM `overview_material_sub`),
       (SELECT COUNT(*) FROM `overview_material_sub_bak_20261231`);


-- ------------------------------------------------------------
-- 步驟 2. 修改結構
-- ------------------------------------------------------------
ALTER TABLE `overview_sub`
  ADD COLUMN `source_slot` tinyint(4) DEFAULT NULL COMMENT '來源下包欄位序號 1/2/3/4/9/10' AFTER `builder_id`;

ALTER TABLE `overview_material_sub`
  ADD COLUMN `seq_old` int(11) DEFAULT NULL COMMENT '改版前 seq（overview_sub.auto_seq）' AFTER `seq2`,
  ADD COLUMN `seq2_old` int(11) DEFAULT NULL COMMENT '改版前 seq2（overview_material_building.auto_seq）' AFTER `seq_old`,
  ADD COLUMN `floor_sort` int(11) NOT NULL DEFAULT 9999 COMMENT '樓層排序：B1F=-1, 1F=1, RF=1000, R1F=1001' AFTER `floor`,
  ADD KEY `idx_floor_sort` (`case_id`,`seq`,`seq2`,`floor_sort`);


-- ------------------------------------------------------------
-- 步驟 3. 回填 overview_material_sub 的樓層排序值（可重複執行）
--         seq_old、seq2_old 先保持 NULL，由物資資料轉換 SQL 寫入
-- ------------------------------------------------------------
UPDATE `overview_material_sub`
SET `floor_sort` = CASE
  WHEN UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))) REGEXP '^B[0-9]+F?$'
    THEN -CAST(REPLACE(SUBSTRING(UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))), 2), 'F', '') AS SIGNED)
  WHEN UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))) REGEXP '^[0-9]+F?$'
    THEN CAST(REPLACE(UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))), 'F', '') AS SIGNED)
  WHEN UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))) IN ('RF', 'R')
    THEN 1000
  WHEN UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))) REGEXP '^R[0-9]+F?$'
    THEN 1000 + CAST(REPLACE(SUBSTRING(UPPER(TRIM(SUBSTRING_INDEX(`floor`, ',', 1))), 2), 'F', '') AS SIGNED)
  ELSE 9999
END;


-- ------------------------------------------------------------
-- 步驟 4. 檢查
-- ------------------------------------------------------------
-- 4-1. 結構應與測試區相同（AUTO_INCREMENT 數字不同是正常的）
SHOW CREATE TABLE `overview_sub`;
SHOW CREATE TABLE `overview_building`;
SHOW CREATE TABLE `overview_material_sub`;

-- 4-2. 物資時程中無法判斷樓層、會排在最後的資料
SELECT `floor`, COUNT(*) AS cnt
FROM `overview_material_sub`
WHERE `floor_sort` = 9999
GROUP BY `floor`;


-- ============================================================
-- 還原（需要時才手動執行，平常不要跑）
-- ============================================================
-- 方式 A：只退回結構，保留之後新增或修改的資料
--         只能在「物資資料轉換」之前使用，轉換後 seq_old、seq2_old 是原始關聯，不可刪除
-- ALTER TABLE `overview_sub` DROP COLUMN `source_slot`;
-- ALTER TABLE `overview_material_sub`
--   DROP KEY `idx_floor_sort`,
--   DROP COLUMN `floor_sort`,
--   DROP COLUMN `seq2_old`,
--   DROP COLUMN `seq_old`;
--
-- 方式 B：三張表一起退回備份當下，備份之後的異動不會在還原後的表裡
--         若已執行 03_cleanup，overview_manpower_sub、overview_material_building、CaseManagement 也要一起還原
-- RENAME TABLE
--   `overview_sub`                       TO `overview_sub_failed_20261231`,
--   `overview_sub_bak_20261231`          TO `overview_sub`,
--   `overview_building`                  TO `overview_building_failed_20261231`,
--   `overview_building_bak_20261231`     TO `overview_building`,
--   `overview_material_sub`              TO `overview_material_sub_failed_20261231`,
--   `overview_material_sub_bak_20261231` TO `overview_material_sub`;
