-- =====================================================================
--  데모 시나리오 2개  (과제 가이드라인: ⌈조원 3명 / 2⌉ = 2개, 모두 2개 이상 테이블 조인)
--    데모 1 ★  특정 시점 투입 현황          기본 업무(Problem Description) · 대표 시나리오 · 성능 향상 기법 적용
--    데모 2    고객사 변경요청 처리 현황     조별 특화 비즈니스 로직 A
--  실행: docker exec -i si_pms_db mysql -t -uroot -proot1234 --default-character-set=utf8mb4 si_pms < db/demo/demo_scenarios.sql
--  해설: docs/05_데모시나리오.md  ·  성능 실험: scripts/perf_benchmark.py, docs/06_성능향상기법_실험.md
--  (설계 보고 때의 S2 가 데모 1, S7 이 데모 2 이다. 그 밖의 화면용 조회 질의는 db/demo/report_queries.sql)
-- =====================================================================
SET NAMES utf8mb4;
USE si_pms;

-- =====================================================================
-- [데모 1] ★ 대표 시나리오 ★  특정 시점 투입 현황
--   업무 질문: "2025-06-01 에 어떤 직원이 어느 프로젝트에 어떤 직무로 참여하고 있었는가?"  (Problem Description ¶3, 경영진 요구)
--   투입 이력을 지우지 않고 기간(start_date ~ end_date)으로 쌓아 두었기 때문에 어느 날짜든 같은 질의로 답한다.
-- =====================================================================
SET @as_of := '2025-06-01';

-- [1-1] 핵심 질의: assignment ⋈ project ⋈ client ⋈ employee ⋈ developer ⋈ job_role   (6개 테이블)
SELECT CONCAT('[데모 1-1] ', @as_of, ' 시점에 누가 어느 프로젝트에 어떤 직무로 투입되어 있었는가') AS demo;
SELECT p.project_code, p.project_name, c.client_name,
       e.emp_no, e.emp_name, d.skill_grade, r.role_name,
       a.start_date, a.end_date, a.participation_rate
  FROM assignment a
  JOIN project   p ON p.project_id = a.project_id
  JOIN client    c ON c.client_id  = p.client_id
  JOIN employee  e ON e.emp_id     = a.emp_id
  JOIN developer d ON d.emp_id     = a.emp_id
  JOIN job_role  r ON r.role_id    = a.role_id
 WHERE a.start_date <= @as_of AND a.end_date >= @as_of
 ORDER BY p.project_code, r.sort_order, e.emp_name;

-- [1-2] 같은 시점을 프로젝트 단위로 요약: 인원 · 투입 공수(FTE) · PM · 직무 구성   (5개 테이블)
SELECT CONCAT('[데모 1-2] ', @as_of, ' 시점 프로젝트별 인원과 직무 구성') AS demo;
SELECT p.project_code, p.project_name, c.client_name,
       COUNT(*)                                              AS headcount,
       ROUND(SUM(a.participation_rate) / 100, 1)             AS fte,
       MAX(CASE WHEN r.role_code = 'PM' THEN e.emp_name END) AS pm_name,
       GROUP_CONCAT(CONCAT(r.role_name, ' ', e.emp_name) ORDER BY r.sort_order, e.emp_name SEPARATOR ', ') AS members
  FROM assignment a
  JOIN project   p ON p.project_id = a.project_id
  JOIN client    c ON c.client_id  = p.client_id
  JOIN employee  e ON e.emp_id     = a.emp_id
  JOIN job_role  r ON r.role_id    = a.role_id
 WHERE a.start_date <= @as_of AND a.end_date >= @as_of
 GROUP BY p.project_id, p.project_code, p.project_name, c.client_name
 ORDER BY p.project_code;

-- [1-3] 실행 계획: 성능 향상 기법으로 넣은 커버링 인덱스 idx_assignment_period 를 쓰는지 확인
--       (100만 건 비교 실험은 scripts/perf_benchmark.py — 인덱스 없음 / 복합 / 커버링)
SELECT '[데모 1-3] 핵심 질의의 실행 계획 (assignment 의 key 가 idx_assignment_period 인지 확인)' AS demo;
EXPLAIN
SELECT p.project_code, p.project_name, c.client_name,
       e.emp_no, e.emp_name, d.skill_grade, r.role_name,
       a.start_date, a.end_date, a.participation_rate
  FROM assignment a
  JOIN project   p ON p.project_id = a.project_id
  JOIN client    c ON c.client_id  = p.client_id
  JOIN employee  e ON e.emp_id     = a.emp_id
  JOIN developer d ON d.emp_id     = a.emp_id
  JOIN job_role  r ON r.role_id    = a.role_id
 WHERE a.start_date <= @as_of AND a.end_date >= @as_of;

-- =====================================================================
-- [데모 2]  고객사 변경요청 처리 현황  (조별 특화 비즈니스 로직 A)
--   업무 질문: "프로젝트에 들어온 변경요청이 지금 어디까지 처리됐고, 반영된 요청은 계획을 얼마나 바꿨는가?"
--   흐름: PM 접수 → PM 검토안(제안 종료예정일·추가 금액) → 경영진 승인 → 고객 동의 → 계획 반영(전후 값 이력)
-- =====================================================================

-- [2-1] 핵심 질의: change_request ⋈ project ⋈ client ⋈ client_contact(요청자) ⋈ employee(접수 PM)
--                 ⟕ change_review(최신 차수) ⟕ employee(결정자) ⟕ client_contact(동의자) ⟕ change_history ⟕ employee(반영자)
--       테이블 7개를 10번 참조. 아직 검토·동의·반영되지 않은 요청도 보이도록 뒤쪽은 모두 LEFT JOIN
SELECT '[데모 2-1] 변경요청 처리 현황 (요청마다 최신 검토안 기준, 미처리 요청 포함)' AS demo;
SELECT cr.cr_no, p.project_code, c.client_name, cc.contact_name AS requested_by, cr.title, cr.status,
       rv.version_no, rv.proposed_end_date, rv.additional_amount,
       rv.decision, ex.emp_name AS decided_by, rv.consent, ccs.contact_name AS consent_by,
       h.before_end_date, h.after_end_date, h.before_amount, h.after_amount, ap.emp_name AS applied_by
  FROM change_request cr
  JOIN project  p  ON p.project_id = cr.project_id
  JOIN client   c  ON c.client_id  = p.client_id
  JOIN client_contact cc ON cc.contact_id = cr.contact_id
  JOIN employee pm ON pm.emp_id = cr.received_by_emp_id
  LEFT JOIN change_review rv ON rv.cr_id = cr.cr_id
        AND rv.version_no = (SELECT MAX(x.version_no) FROM change_review x WHERE x.cr_id = cr.cr_id)
  LEFT JOIN employee ex ON ex.emp_id = rv.decided_by_emp_id
  LEFT JOIN client_contact ccs ON ccs.contact_id = rv.consent_contact_id
  LEFT JOIN change_history h ON h.review_id = rv.review_id
  LEFT JOIN employee ap ON ap.emp_id = h.applied_by_emp_id
 ORDER BY p.project_code, cr.cr_no;

-- [2-2] 재검토 이력: 검토안이 두 차수 이상인 요청의 차수별 제안·결정·동의   (5개 테이블)
--       승인·동의가 끝난 뒤 내용이 바뀌면 기존 검토안을 고치지 않고 새 차수를 쌓는다 (요청 1 : 검토안 N)
SELECT '[데모 2-2] 재검토된 요청의 차수별 검토안' AS demo;
SELECT cr.cr_no, cr.title, rv.version_no, pm.emp_name AS reviewer, rv.proposed_end_date, rv.additional_amount,
       rv.decision, ex.emp_name AS decided_by, rv.decided_at, rv.consent, cc.contact_name AS consent_by, rv.consent_date
  FROM change_request cr
  JOIN change_review  rv ON rv.cr_id = cr.cr_id
  JOIN employee       pm ON pm.emp_id = rv.reviewer_emp_id
  LEFT JOIN employee       ex ON ex.emp_id = rv.decided_by_emp_id
  LEFT JOIN client_contact cc ON cc.contact_id = rv.consent_contact_id
 WHERE cr.cr_id IN (SELECT cr_id FROM change_review GROUP BY cr_id HAVING COUNT(*) > 1)
 ORDER BY cr.cr_no, rv.version_no;
