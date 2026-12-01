"""
최종보고서 PDF 생성
  .venv/bin/python scripts/build_final_report.py     →  docs/10_최종보고서.pdf

* docs/10_최종보고서.md 의 `<!-- include: 파일 -->` 자리에 docs/05·06·07 본문을 넣어 한 문서로 만든다.
  (05·06·07 을 고치면 다시 실행하면 되고, 보고서와 원본이 어긋나지 않는다)
* 그림 2개도 여기서 만든다.
    docs/report/architecture.png   시스템 구성도 (Graphviz)
    docs/report/perf_chart.svg     성능 실험 그래프 (docs/06_perf_results.md 의 측정값)
* 필요: graphviz(dot), Google Chrome, `pip install markdown`
"""
import re
import subprocess
import tempfile
from pathlib import Path

import markdown

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
FIG = DOCS / "report"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
FONT = "Apple SD Gothic Neo"


# --------------------------------------------------------------------- 그림 1: 시스템 구성도
def tier(title, color, rows, across=False):
    """계층 하나를 표 하나로. rows = [(이름, 설명)]. across=True 면 칸을 가로로 늘어놓는다."""
    head = f'<TR><TD COLSPAN="{len(rows) if across else 2}" ALIGN="LEFT" BGCOLOR="{color}"><B>{title}</B></TD></TR>'
    if across:
        body = "<TR>" + "".join(f'<TD ALIGN="LEFT" BALIGN="LEFT"><B>{n}</B><BR/><FONT POINT-SIZE="11">{d}</FONT></TD>' for n, d in rows) + "</TR>"
    else:
        body = "".join(f'<TR><TD ALIGN="LEFT"><B>{n}</B></TD><TD ALIGN="LEFT"><FONT POINT-SIZE="11">{d}</FONT></TD></TR>' for n, d in rows)
    return (f'<<TABLE BORDER="1" CELLBORDER="1" CELLSPACING="0" CELLPADDING="6" COLOR="#b8b6ad" BGCOLOR="#ffffff">{head}{body}</TABLE>>')


def build_architecture():
    users = tier("사용자 — 웹 브라우저", "#e6e5df", [
        ("사내 사용자", "경영진 · PM · 개발자 · 교육 담당자<BR/>로그인 세션, 역할별 메뉴"),
        ("발주처 담당자", "고객 평가서 작성<BR/>1회용 토큰 링크, 로그인 없음")], across=True)
    app = tier("웹 애플리케이션 — Flask 3 (Python) · 서버 렌더링 · 39개 경로", "#cfe0f7", [
        ("auth · employees", "회원가입(ID 중복확인) · 내 정보 · 보유 기술 · 직원 검색"),
        ("projects · evaluations", "프로젝트 · 투입 · 고객 / PM / 동료 평가"),
        ("reports", "경영진 대시보드 · 평가 결과 · 인센티브 · <B>시점별 투입 현황 (데모 1)</B>"),
        ("changes  [특화 A]", "변경요청 접수 · 검토안 · 승인 · 동의 · 반영 · <B>처리 현황 (데모 2)</B>"),
        ("training  [특화 B]", "역량개선계획 · 교육 신청 · 수료 기록"),
        ("db.py", "DB 접근 계층 (PyMySQL) — 요청당 연결 1개, 명시적 commit / rollback, DB 가 거부한 사유를 화면 메시지로")])
    db = tier("데이터베이스 — MySQL 8.0 · 스키마 si_pms (Docker 컨테이너)", "#cfeadb", [
        ("테이블 28 · 외래키 43", "직원 7 · 프로젝트 6 · 평가 7 · 변경요청 3 · 교육 4 · 채번 1 — 슈퍼타입-서브타입 2곳"),
        ("무결성 규칙 BR-01~30", "트리거 23 · 프로시저 6 · CHECK 11 — 화면을 거치지 않는 SQL 에도 똑같이 적용"),
        ("뷰 6", "가중 종합점수 · 최신 검토안 · 교육 이수 상태처럼 여러 화면이 함께 쓰는 계산"),
        ("인덱스", "<B>idx_assignment_period — 커버링 인덱스 (데모 1 의 성능 향상 기법)</B>"),
        ("계정 권한", "앱 계정 pms 는 직원 · 개발자 · 지원직에 SELECT · UPDATE 만, 등록은 프로시저로만")])
    tools = tier("스크립트", "#eee3c8", [
        ("초기 적재", "db/init/00~04*.sql<BR/>컨테이너 첫 기동 때 자동 실행"),
        ("성능 실험", "perf_benchmark.py<BR/>si_pms_perf 에 투입 100만 건"),
        ("검증", "smoke_test.sh · e2e_test.sh<BR/>constraint_tests.sql")], across=True)
    dot = f"""digraph arch {{
  rankdir=TB; ranksep=0.55; bgcolor="white";
  node [shape=plain fontname="{FONT}" fontsize=12];
  edge [fontname="{FONT}" fontsize=11 color="#52514e" fontcolor="#52514e" arrowsize=0.8 penwidth=1.3];
  users [label={users}];
  app   [label={app}];
  db    [label={db}];
  tools [label={tools}];
  users -> app  [label="   HTTP 요청 / HTML 응답" dir=both];
  app   -> db   [label="   SQL — 앱 계정 pms, 파라미터 바인딩"];
  db    -> tools [label="   SQL — 관리자 계정" dir=back style=dashed];
}}"""
    FIG.mkdir(exist_ok=True)
    (FIG / "architecture.dot").write_text(dot, encoding="utf-8")
    subprocess.run(["dot", "-Tpng", "-Gdpi=170", str(FIG / "architecture.dot"), "-o", str(FIG / "architecture.png")], check=True)
    print("saved", FIG / "architecture.png")


# --------------------------------------------------------------------- 그림 2: 성능 실험 그래프
# 묶은 세로 막대(조건 3개 × 기준일 3개). 인쇄용 정적 그림이라 호버는 없고, 값 전체는 보고서의 표가 싣는다.
SERIES = [("A", "A. 인덱스 없음", "#2a78d6"), ("B", "B. 복합 인덱스 (end_date, start_date)", "#eb6834"),
          ("C", "C. 커버링 인덱스 (채택)", "#1baf7a")]
INK, INK2, MUTED, GRID, AXIS, SURFACE = "#0b0b0b", "#52514e", "#898781", "#e1e0d9", "#c3c2b7", "#fcfcfb"


def read_perf():
    data = {}                                   # {기준일: {"A": ms, "B": ms, "C": ms}}
    for line in (DOCS / "06_perf_results.md").read_text(encoding="utf-8").splitlines():
        m = re.match(r"\| ([ABC])\. [^|]*\| (\d{4}-\d\d-\d\d) \|[^|]*\| ([\d.]+) \|", line)
        if m:
            data.setdefault(m.group(2), {})[m.group(1)] = float(m.group(3))
    assert len(data) == 3 and all(len(v) == 3 for v in data.values()), data
    return dict(sorted(data.items(), reverse=True))            # 최근 → 과거


def build_perf_chart():
    data = read_perf()
    W, H, L, R, T, B = 760, 380, 56, 20, 74, 58
    pw, ph, ymax = W - L - R, H - T - B, 200
    y = lambda v: T + ph - v / ymax * ph
    bw, gap = 24, 2
    names = {0: "최근", 1: "중간", 2: "과거"}
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
         f'font-family="\'{FONT}\', system-ui, sans-serif" role="img" '
         f'aria-label="데모 1 질의 응답 시간: 인덱스 없음, 복합 인덱스, 커버링 인덱스 비교">',
         f'<rect width="{W}" height="{H}" fill="{SURFACE}"/>',
         f'<text x="{L}" y="24" font-size="15" font-weight="600" fill="{INK}">데모 1 질의 응답 시간 (ms, 낮을수록 빠름)</text>',
         f'<text x="{L}" y="43" font-size="11.5" fill="{INK2}">투입 100만 건 · 조건별 5회 실행 중앙값 · 막대 위 숫자는 커버링 인덱스의 값과 인덱스 없음 대비 배수</text>']
    x = L                                                       # 범례 (계열 2개 이상이면 항상)
    for _, label, color in SERIES:
        o.append(f'<rect x="{x}" y="54" width="12" height="12" rx="2" fill="{color}"/>'
                 f'<text x="{x + 17}" y="64.5" font-size="11.5" fill="{INK2}">{label}</text>')
        x += 17 + len(label) * 8.2 + 18
    for v in (0, 50, 100, 150, 200):                            # 눈금선 · y축 눈금
        o.append(f'<line x1="{L}" x2="{W - R}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="{AXIS if v == 0 else GRID}" stroke-width="1"/>'
                 f'<text x="{L - 8}" y="{y(v) + 4:.1f}" font-size="11" text-anchor="end" fill="{MUTED}">{v}</text>')
    group = pw / len(data)
    for gi, (d, vals) in enumerate(data.items()):
        x0 = L + gi * group + (group - (3 * bw + 2 * gap)) / 2
        for si, (key, _, color) in enumerate(SERIES):
            bx, top, r = x0 + si * (bw + gap), y(vals[key]), 4
            o.append(f'<path d="M{bx:.1f},{y(0):.1f} V{top + r:.1f} Q{bx:.1f},{top:.1f} {bx + r:.1f},{top:.1f} '
                     f'H{bx + bw - r:.1f} Q{bx + bw:.1f},{top:.1f} {bx + bw:.1f},{top + r:.1f} V{y(0):.1f} Z" fill="{color}"/>')
        cx = x0 + 2 * (bw + gap) + bw / 2                        # C 막대에만 값 표시 (나머지는 축과 표)
        o.append(f'<text x="{cx + bw / 2 + 6:.1f}" y="{y(vals["C"]) + 4:.1f}" font-size="11.5" fill="{INK}">'
                 f'<tspan font-weight="600">{vals["C"]:.1f}</tspan> · {vals["A"] / vals["C"]:.1f}배</text>')
        mid = x0 + (3 * bw + 2 * gap) / 2
        o.append(f'<text x="{mid:.1f}" y="{H - B + 20}" font-size="12" text-anchor="middle" fill="{INK}">기준일 {d}</text>'
                 f'<text x="{mid:.1f}" y="{H - B + 37}" font-size="11" text-anchor="middle" fill="{MUTED}">{names[gi]} 시점</text>')
    o.append("</svg>")
    (FIG / "perf_chart.svg").write_text("\n".join(o), encoding="utf-8")
    print("saved", FIG / "perf_chart.svg")


# --------------------------------------------------------------------- 본문 조립
def included(name):
    """부속 문서의 제목(H1)과 머리 인용문을 떼고, 제목 수준을 한 단계 내리고, 절 번호를 지운다."""
    lines = (DOCS / name).read_text(encoding="utf-8").splitlines()
    i = next(k for k, l in enumerate(lines) if l.startswith("## "))
    out, fence = [], False
    for l in lines[i:]:
        if l.startswith("```"):
            fence = not fence
        if not fence and re.match(r"#{2,4} ", l):
            l = "#" + re.sub(r"^(#+ )\d+\. ", r"\1", l)
        out.append(l)
    return "\n".join(out).rstrip().rstrip("-").rstrip()


def assemble():
    src = (DOCS / "10_최종보고서.md").read_text(encoding="utf-8")
    src = re.sub(r"<!-- md-only -->.*?<!-- /md-only -->\n", "", src, flags=re.S)        # 마크다운으로 볼 때만 필요한 안내문
    return re.sub(r"<!-- include: (\S+) -->\n", lambda m: included(m.group(1)) + "\n", src)


CSS = """
@page { size: A4; margin: 17mm 15mm 18mm; @bottom-center { content: counter(page); font-size: 9pt; color: #777; } }
@page :first { @bottom-center { content: ""; } }
body { font-family: "Apple SD Gothic Neo", "Noto Sans KR", sans-serif; font-size: 10.2pt; line-height: 1.55; color: #111; }
h1 { font-size: 25pt; margin: 60mm 0 6mm; line-height: 1.25; }
h1 + p { font-size: 12.5pt; color: #444; }
h2 { font-size: 16pt; border-bottom: 2px solid #222; padding-bottom: 3px; margin-top: 0; page-break-before: always; }
h3 { font-size: 12.5pt; margin: 18px 0 6px; page-break-after: avoid; }
h4 { font-size: 10.8pt; margin: 14px 0 4px; page-break-after: avoid; }
p { margin: 5px 0; } ul, ol { margin: 4px 0; padding-left: 20px; } li { margin: 2px 0; }
table { border-collapse: collapse; width: 100%; font-size: 9pt; margin: 7px 0 10px; }
th, td { border: 1px solid #b9b9b4; padding: 3px 5px; vertical-align: top; word-break: keep-all; overflow-wrap: break-word; }
th { background: #eeeeea; }
tr { page-break-inside: avoid; }
table.wide { font-size: 7.2pt; } table.wide th, table.wide td { padding: 2px 3px; }
code { font-family: Menlo, monospace; font-size: 8.4pt; background: #f1f1ee; padding: 0 2px; border-radius: 2px; overflow-wrap: anywhere; }
td code, th code { font-size: 7.8pt; }
pre { background: #f6f6f3; border: 1px solid #deded8; border-radius: 4px; padding: 7px 9px; white-space: pre-wrap; page-break-inside: avoid; }
pre code { background: none; padding: 0; font-size: 7.9pt; line-height: 1.4; }
blockquote { color: #444; border-left: 3px solid #bbb; margin: 7px 0; padding: 1px 10px; font-size: 9.4pt; }
img { max-width: 100%; max-height: 150mm; display: block; margin: 6px auto; }
img[src*="screenshots/"] { width: 100%; height: 92mm; object-fit: cover; object-position: top; border: 1px solid #ccc; }  /* 긴 화면은 윗부분만 */
td img[src*="screenshots/"] { height: 62mm; }
hr { border: 0; border-top: 1px solid #ccc; margin: 12px 0; }
.cover + table { width: 82%; font-size: 10.5pt; margin-top: 16mm; }
.cover + table td { border: 0; border-bottom: 1px solid #ccc; padding: 7px 4px; }
.cover + table td:first-child { white-space: nowrap; font-weight: 600; width: 1%; padding-right: 18px; }
.cover + table th { display: none; }
.toc a { color: inherit; text-decoration: none; }
.toc { columns: 2; column-gap: 12mm; }
.toc ul { list-style: none; padding-left: 0; margin: 0; } .toc > ul > li { margin: 0 0 9px; font-weight: 600; break-inside: avoid; }
.toc ul ul { padding-left: 16px; font-weight: 400; font-size: 9.4pt; } .toc ul ul li { margin: 1px 0; }
"""


def build_pdf():
    md = assemble()
    html = markdown.markdown(md, extensions=["tables", "fenced_code", "toc"], extension_configs={"toc": {"toc_depth": "2-3"}})
    html = re.sub(r"<table>(?=(.*?)</thead>)",                                            # 열 9개 이상인 표는 작은 글씨로
                  lambda m: '<table class="wide">' if m.group(1).count("<th") >= 9 else "<table>", html, flags=re.S)
    html = re.sub(r"<td[^>]*>.*?</td>",                                                    # 표 칸의 날짜·번호가 하이픈에서 꺾이지 않게
                  lambda m: re.sub(r"(?<=[0-9A-Z])-(?=\d)", "\u2011", m.group(0)) if "<code" not in m.group(0) else m.group(0),
                  html, flags=re.S)
    page = (f'<!doctype html><html lang="ko"><head><meta charset="utf-8"><base href="file://{DOCS}/">'
            f"<title>SI-PMS 최종보고서</title><style>{CSS}</style></head><body>{html}</body></html>")
    out = DOCS / "10_최종보고서.pdf"
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "report.html"
        src.write_text(page, encoding="utf-8")
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--no-pdf-header-footer", "--allow-file-access-from-files",
                        f"--user-data-dir={tmp}/chrome", f"--print-to-pdf={out}", f"file://{src}"],
                       check=True, capture_output=True)
    print("saved", out, f"({out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build_architecture()
    build_perf_chart()
    build_pdf()
