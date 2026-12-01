#!/usr/bin/env bash
# 최종(4차) 제출 파일을 docs/제출물/4차_최종보고_1207/ 에 모은다 (원본을 복사하므로 원본을 고친 뒤 다시 실행)
#   .venv/bin/python scripts/build_final_report.py && ./scripts/collect_submissions.sh
# 1~3차 폴더는 이미 제출한 것이라 건드리지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=docs/제출물
F="$OUT/4차_최종보고_1207"
rm -rf "$F"
mkdir -p "$F/SQL" "$F/실행결과/화면"

# 최종보고서: 시스템 아키텍처 · 데모 시나리오(SQL Query) · 성능 향상 기법 및 실험 결과 · 핵심 설계 결정
cp docs/10_최종보고서.pdf "$F/최종보고서.pdf"

# 생성·적재 스크립트(실행 순서대로). 테이블 생성(01)과 테스트 데이터 삽입(03)은 별도 파일 — 과제 4절
cp db/init/00_privileges.sql db/init/01_schema.sql db/init/02_logic.sql db/init/03_seed.sql db/init/04_privileges.sql "$F/SQL/"
# 데모 시나리오 2개, 규칙 검증, 인덱스 비교 재현
cp db/demo/demo_scenarios.sql db/demo/constraint_tests.sql db/perf/perf_indexes.sql "$F/SQL/"

# 실행 결과
cp docs/05_데모시나리오_실행결과.txt "$F/실행결과/데모시나리오_실행결과.txt"
cp docs/06_perf_results.md "$F/실행결과/성능실험_원시결과.md"
cp docs/06_perf_results_재현_1201.md "$F/실행결과/성능실험_재현_1201.md"
for s in 14_staffing_at_date 30_change_report 31_change_decision 32_change_applied 33_project_changes; do
  cp "docs/screenshots/$s.jpg" "$F/실행결과/화면/"
done
cp scripts/perf_benchmark.py "$F/"          # 성능 실험 스크립트 (저장소 안에서 실행)

cat > "$OUT/README.md" <<'EOF'
# 제출물

과제 PDF 3. Schedule 의 산출물을 일정별로 모았습니다. 1~3차 폴더는 제출한 그대로이고, `./scripts/collect_submissions.sh` 는 **4차 폴더만** 최신 원본으로 다시 채웁니다. **이 폴더의 파일을 직접 고치지 마세요.**

| 일정 | 산출물 (PDF) | 파일 | 상태 |
|---|---|---|---|
| 1차 10/26 | 요구사항 정의서 ("Problem Description" only) | `1차_분석보고_1026/01-1_요구사항정의서.xlsx` | 제출 완료 |
| 2차 11/09 | E-R Diagram, 데이터베이스 정의서 (테이블 정의서 + 조별 특화 비즈니스 로직 고도화 방안) | `2차_설계보고_1109/` | 제출 완료 |
| 3차 11/23 | CRUD Matrix, 데이터베이스 생성 및 적재 스크립트, 테이블 생성 및 데이터 적재 증빙 | `3차_구축보고_1123/` | 제출 완료 |
| 4차 12/07 | **최종보고서**: 시스템 아키텍처, 데모 시나리오(SQL Query), 성능 향상 기법 및 실험 결과, 핵심 설계 결정 보고서 | `4차_최종보고_1207/최종보고서.pdf` | 준비됨 |
| 4차 12/07 | 테이블 생성 · 테스트 데이터 삽입 SQL (별도 파일로 반드시 포함) | `4차_최종보고_1207/SQL/01_schema.sql`, `03_seed.sql` (+ `00`·`02`·`04` 실행 순서대로) | 준비됨 |
| 4차 12/07 | 데모 시나리오 2개의 SQL, 규칙 검증, 인덱스 비교 | `4차_최종보고_1207/SQL/demo_scenarios.sql`, `constraint_tests.sql`, `perf_indexes.sql` | 준비됨 |
| 4차 12/07 | 실행 결과 (데모 SQL 결과, 성능 실험 측정값, 데모 화면) | `4차_최종보고_1207/실행결과/` | 준비됨 |
| 4차 12/07 | 성능 실험 스크립트 | `4차_최종보고_1207/perf_benchmark.py` | 준비됨 |

4차 SQL 의 `03_seed.sql` 은 3차 제출본에서 직원 33명의 주민등록번호 값만 달라졌습니다(생년을 입사일에 맞추고, 검증식과 어긋나게 해 실존 번호가 될 수 없게 함).

제출 규칙(PDF 4절): 테이블 생성·테스트 데이터 삽입 SQL 은 별도 파일로 반드시 포함. 12/07 23:59 LMS, 이후에는 받지 않음.
EOF
echo "collected into $F:"; find "$F" -type f | sort | sed "s|^$F/|  |"
