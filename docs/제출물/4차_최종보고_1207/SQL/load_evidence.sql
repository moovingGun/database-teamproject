-- =====================================================================
--  적재 증빙: 빈 DB 에 db/init/00~04*.sql 을 순서대로 실행한 직후의 상태
--  실행: docker exec -i <컨테이너> mysql -t -uroot -p si_pms < db/demo/load_evidence.sql
--  (테이블 목록은 01_schema.sql 의 CREATE TABLE 순서 그대로)
-- =====================================================================
SELECT '[1] 실행 환경' AS evidence;
SELECT VERSION() AS mysql_version, DATABASE() AS db, @@character_set_database AS charset, @@collation_database AS collation, NOW() AS checked_at;

SELECT '[2] 생성된 객체 수' AS evidence;
SELECT '테이블' AS object_type, COUNT(*) AS cnt FROM information_schema.tables WHERE table_schema='si_pms' AND table_type='BASE TABLE'
UNION ALL SELECT '컬럼', COUNT(*) FROM information_schema.columns c JOIN information_schema.tables t USING (table_schema, table_name) WHERE c.table_schema='si_pms' AND t.table_type='BASE TABLE'
UNION ALL SELECT '외래키', COUNT(*) FROM information_schema.referential_constraints WHERE constraint_schema='si_pms'
UNION ALL SELECT 'CHECK 제약', COUNT(*) FROM information_schema.check_constraints WHERE constraint_schema='si_pms'
UNION ALL SELECT '뷰', COUNT(*) FROM information_schema.views WHERE table_schema='si_pms'
UNION ALL SELECT '트리거', COUNT(*) FROM information_schema.triggers WHERE trigger_schema='si_pms'
UNION ALL SELECT '프로시저', COUNT(*) FROM information_schema.routines WHERE routine_schema='si_pms' AND routine_type='PROCEDURE'
UNION ALL SELECT '함수', COUNT(*) FROM information_schema.routines WHERE routine_schema='si_pms' AND routine_type='FUNCTION';

SELECT '[3] 테이블별 적재 건수 (28개)' AS evidence;
SELECT x.table_name, x.table_comment, x.row_count FROM (
SELECT 'seq_counter', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='seq_counter'), COUNT(*) FROM seq_counter
UNION ALL SELECT 'client', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='client'), COUNT(*) FROM client
UNION ALL SELECT 'client_contact', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='client_contact'), COUNT(*) FROM client_contact
UNION ALL SELECT 'employee', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='employee'), COUNT(*) FROM employee
UNION ALL SELECT 'developer', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='developer'), COUNT(*) FROM developer
UNION ALL SELECT 'staff', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='staff'), COUNT(*) FROM staff
UNION ALL SELECT 'user_account', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='user_account'), COUNT(*) FROM user_account
UNION ALL SELECT 'skill', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='skill'), COUNT(*) FROM skill
UNION ALL SELECT 'employee_skill', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='employee_skill'), COUNT(*) FROM employee_skill
UNION ALL SELECT 'project', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='project'), COUNT(*) FROM project
UNION ALL SELECT 'project_skill', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='project_skill'), COUNT(*) FROM project_skill
UNION ALL SELECT 'job_role', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='job_role'), COUNT(*) FROM job_role
UNION ALL SELECT 'assignment', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='assignment'), COUNT(*) FROM assignment
UNION ALL SELECT 'evaluation', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='evaluation'), COUNT(*) FROM evaluation
UNION ALL SELECT 'customer_eval', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='customer_eval'), COUNT(*) FROM customer_eval
UNION ALL SELECT 'pm_eval', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='pm_eval'), COUNT(*) FROM pm_eval
UNION ALL SELECT 'peer_eval', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='peer_eval'), COUNT(*) FROM peer_eval
UNION ALL SELECT 'eval_item', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='eval_item'), COUNT(*) FROM eval_item
UNION ALL SELECT 'eval_detail', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='eval_detail'), COUNT(*) FROM eval_detail
UNION ALL SELECT 'eval_type_weight', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='eval_type_weight'), COUNT(*) FROM eval_type_weight
UNION ALL SELECT 'grade_history', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='grade_history'), COUNT(*) FROM grade_history
UNION ALL SELECT 'change_request', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='change_request'), COUNT(*) FROM change_request
UNION ALL SELECT 'change_review', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='change_review'), COUNT(*) FROM change_review
UNION ALL SELECT 'change_history', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='change_history'), COUNT(*) FROM change_history
UNION ALL SELECT 'training_course', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='training_course'), COUNT(*) FROM training_course
UNION ALL SELECT 'training_session', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='training_session'), COUNT(*) FROM training_session
UNION ALL SELECT 'development_plan', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='development_plan'), COUNT(*) FROM development_plan
UNION ALL SELECT 'training_enrollment', (SELECT table_comment FROM information_schema.tables WHERE table_schema='si_pms' AND table_name='training_enrollment'), COUNT(*) FROM training_enrollment
) AS x (table_name, table_comment, row_count);

SELECT '[4] 적재 데이터 정합성 점검' AS evidence;
SELECT '서브타입 없는 직원' AS check_item, COUNT(*) AS cnt, '0 이어야 함' AS expected
  FROM employee e LEFT JOIN developer d ON d.emp_id = e.emp_id LEFT JOIN staff s ON s.emp_id = e.emp_id WHERE d.emp_id IS NULL AND s.emp_id IS NULL
UNION ALL SELECT '개발자이면서 지원직인 직원', COUNT(*), '0 이어야 함' FROM developer d JOIN staff s ON s.emp_id = d.emp_id
UNION ALL SELECT '서브타입 없는 평가', COUNT(*), '0 이어야 함'
  FROM evaluation v LEFT JOIN customer_eval c ON c.eval_id = v.eval_id LEFT JOIN pm_eval p ON p.eval_id = v.eval_id LEFT JOIN peer_eval r ON r.eval_id = v.eval_id
 WHERE c.eval_id IS NULL AND p.eval_id IS NULL AND r.eval_id IS NULL
UNION ALL SELECT '직원 수 (개발자 / 지원직)', COUNT(*), CONCAT((SELECT COUNT(*) FROM developer), ' / ', (SELECT COUNT(*) FROM staff)) FROM employee
UNION ALL SELECT '프로젝트 기간을 벗어난 투입', COUNT(*), '0 이어야 함'
  FROM assignment a JOIN project p ON p.project_id = a.project_id WHERE a.start_date < p.start_date OR a.end_date > p.end_date;
