<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"
         import="java.sql.*,JDBC.DBconnect,java.net.URLEncoder" %>
<%! // ===== 유틸 =====
  private String esc(String s){
    if (s == null) return "";
    return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
            .replace("\"","&quot;").replace("'","&#39;");
  }
%>
<%
request.setCharacterEncoding("UTF-8");

// 컨텍스트/리다이렉트
String ctx = request.getContextPath();
String uri = request.getRequestURI();
String qs  = request.getQueryString();
String redirect = uri + (qs != null ? "?" + qs : "");

// 세션
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin = "ADMIN".equalsIgnoreCase(sessionRole);

// 파라미터
String type = request.getParameter("type");
if (type == null) type = "NOTICE";
type = type.toUpperCase();
if (!type.equals("NOTICE") && !type.equals("FREE") && !type.equals("REVIEW")) type = "NOTICE";

String q = request.getParameter("q");
q = (q == null) ? "" : q.trim();

String sort = request.getParameter("sort");
if (sort == null) sort = "recent"; // recent | views
String orderBy = "B.POST_DATE DESC";
if ("views".equalsIgnoreCase(sort)) orderBy = "B.VIEWS DESC, B.POST_DATE DESC";

int pageNo = 1;
try { pageNo = Integer.parseInt(request.getParameter("page")); } catch (Exception ignore) {}
if (pageNo < 1) pageNo = 1;

int size = 10;
try { size = Integer.parseInt(request.getParameter("size")); } catch (Exception ignore) {}
if (size < 5) size = 5;
if (size > 50) size = 50;

int total = 0;
int totalPages = 1;
int offset = (pageNo - 1) * size;

// 라벨
String typeLabel = "공지사항";
if ("FREE".equals(type)) typeLabel = "자유게시판";
else if ("REVIEW".equals(type)) typeLabel = "후기";

// DB
Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

// 목록 결과
java.util.List<java.util.Map<String,Object>> rows = new java.util.ArrayList<>();

try {
  conn = DBconnect.getConnection();

  // 동적 where
  String where = " WHERE B.BOARD_TYPE = ? ";
  boolean hasQ = !q.isEmpty();
  if (hasQ) {
    where += " AND (LOWER(B.TITLE) LIKE ? OR LOWER(B.WRITER) LIKE ?) ";
  }

  // 총 개수
  String countSql = "SELECT COUNT(*) FROM BOARD B " + where;
  ps = conn.prepareStatement(countSql);
  int idx = 1;
  ps.setString(idx++, type);
  if (hasQ) {
    String like = "%" + q.toLowerCase() + "%";
    ps.setString(idx++, like);
    ps.setString(idx++, like);
  }
  rs = ps.executeQuery();
  if (rs.next()) total = rs.getInt(1);
  rs.close(); ps.close();

  if (total == 0) {
    totalPages = 1; pageNo = 1; offset = 0;
  } else {
    totalPages = (int)Math.ceil(total / (double)size);
    if (pageNo > totalPages) { pageNo = totalPages; offset = (pageNo - 1) * size; }
  }

  // 목록 (좋아요/댓글 실제 집계)
  String listSql =
    "SELECT B.POST_ID, B.TITLE, B.WRITER, TO_CHAR(B.POST_DATE,'YYYY-MM-DD') AS DT, " +
    "       NVL(B.VIEWS,0) AS VIEWS, " +
    "       (SELECT COUNT(*) FROM POST_LIKE    L WHERE L.POST_ID = B.POST_ID) AS LIKES, " +
    "       (SELECT COUNT(*) FROM POST_COMMENT C WHERE C.POST_ID = B.POST_ID) AS CMT " +
    "  FROM BOARD B " + where +
    " ORDER BY " + orderBy +
    " OFFSET ? ROWS FETCH NEXT ? ROWS ONLY";

  ps = conn.prepareStatement(listSql);
  idx = 1;
  ps.setString(idx++, type);
  if (hasQ) {
    String like = "%" + q.toLowerCase() + "%";
    ps.setString(idx++, like);
    ps.setString(idx++, like);
  }
  ps.setInt(idx++, offset);
  ps.setInt(idx++, size);

  rs = ps.executeQuery();
  while (rs.next()) {
    java.util.Map<String,Object> m = new java.util.HashMap<>();
    m.put("POST_ID", rs.getInt("POST_ID"));
    m.put("TITLE",   rs.getString("TITLE"));
    m.put("WRITER",  rs.getString("WRITER"));
    m.put("DT",      rs.getString("DT"));
    m.put("VIEWS",   rs.getInt("VIEWS"));
    m.put("LIKES",   rs.getInt("LIKES"));
    m.put("CMT",     rs.getInt("CMT"));
    rows.add(m);
  }
} catch (Exception e) {
  e.printStackTrace();
} finally {
  try { if (rs != null) rs.close(); } catch (Exception ignore) {}
  try { if (ps != null) ps.close(); } catch (Exception ignore) {}
  try { if (conn != null) conn.close(); } catch (Exception ignore) {}
}

// 글쓰기 권한: 로그인 + (공지X 또는 관리자)
boolean canWrite = (sessionUser != null) && (!"NOTICE".equals(type) || isAdmin);

// 네비 표시용
String displayName = (sessionName!=null && !sessionName.isBlank()) ? sessionName : sessionUser;
String badgeChar = (displayName==null || displayName.isBlank()) ? "?" : displayName.substring(0,1).toUpperCase();
if (isAdmin) badgeChar = "관"; // 관리자면 '관'
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title><%=typeLabel%> - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;600;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
:root{ --brand-700:#2e7d32; --brand-500:#43A047; --bg:#f6f8fb; --ink-900:#1f2937; --ink-600:#4b5563; --border:#e5e7eb; }
body{ background:var(--bg); font-family:'Noto Sans KR',system-ui,-apple-system,Segoe UI,Roboto,sans-serif; color:var(--ink-900); }

/* NAV */
.navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
.navbar-brand{ font-weight:800; letter-spacing:.2px; }

/* index와 동일 톤의 NAV 아바타 */
.nav-avatar{
  width:28px;height:28px;border-radius:999px;
  display:inline-flex;align-items:center;justify-content:center;
  font-size:.95rem;font-weight:800;letter-spacing:.1em;
  color:#fff;text-decoration:none;
  background:linear-gradient(135deg,#34d399,#10b981);
  border:2px solid rgba(255,255,255,.45);
  box-shadow:0 0 0 3px rgba(255,255,255,.15), 0 8px 14px rgba(16,185,129,.25);
  transition:transform .12s ease, box-shadow .12s ease, opacity .12s ease;
}
.nav-avatar:hover{ transform:translateY(-1px); box-shadow:0 0 0 3px rgba(255,255,255,.25), 0 12px 20px rgba(16,185,129,.35); opacity:.95; }
.nav-name{ color:#fff!important; font-weight:700; margin-left:.5rem; }

/* LIST */
.board-card{ border:1px solid var(--border); border-radius:16px; box-shadow:0 16px 36px rgba(0,0,0,.06); }
.table thead th{ font-weight:700; color:#374151; }
.table-hover>tbody>tr:hover{ background:#fbfdfb; }
.post-link{ color:#2e7d32; text-decoration:none; font-weight:600; }
.post-link:hover{ text-decoration:underline; }
.badge-type{ font-weight:700; }
.search-chip{ border:1px dashed #c7e7cf; background:#f4fbf5; border-radius:999px; padding:.25rem .75rem; font-size:.85rem; }
.page-ind{ color:#6b7280; font-size:.9rem; }

/* ✅ index 느낌의 '칩' 스타일 (하트/조회) — 박스(테두리) 포함 */
.heart-chip, .view-chip{
  display:inline-flex !important;
  align-items:center; gap:.35rem;
  padding:.25rem .6rem;
  border-radius:999px;
  font-weight:700; font-size:.9rem; line-height:1;
  border:1px solid transparent;
  vertical-align:middle; white-space:nowrap;
}
.heart-chip{ background:#fff1f5; border-color:#fecdd3; color:#e11d48; } /* rose 계열 */
.view-chip { background:#f8fafc; border-color:#e2e8f0; color:#334155; } /* slate 계열 */
.heart-chip i, .view-chip i{ transform:translateY(-1px); }

/* 혹시 아이콘 단독으로 쓰이는 경우의 색 보정 */
.table .bi-heart-fill{ color:#e11d48; }
</style>
</head>
<body>

<!-- NAV -->
<nav class="navbar navbar-expand-lg navbar-dark">
  <div class="container">
    <a class="navbar-brand" href="<%=ctx%>/index.jsp"><i class="bi bi-capsule me-1"></i>VITALINK</a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#topNav">
      <span class="navbar-toggler-icon"></span>
    </button>

    <div class="collapse navbar-collapse" id="topNav">
      <ul class="navbar-nav me-auto mb-2 mb-lg-0">
        <li class="nav-item"><a class="nav-link <%= "NOTICE".equals(type) ? "active" : "" %>" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지사항</a></li>
        <li class="nav-item"><a class="nav-link <%= "FREE".equals(type)   ? "active" : "" %>" href="<%=ctx%>/boardList.jsp?type=FREE">자유게시판</a></li>
        <li class="nav-item"><a class="nav-link <%= "REVIEW".equals(type) ? "active" : "" %>" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기</a></li>
      </ul>

      <div class="d-flex align-items-center ms-auto">
        <%
          if (sessionUser == null) {
        %>
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>"
             class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>"
             class="btn btn-sm btn-outline-light">회원가입</a>
        <%
          } else {
        %>
          <a class="nav-avatar me-2" href="<%=ctx%>/settings.jsp" title="내 계정"><%= esc(badgeChar) %></a>
          <a class="nav-name text-decoration-none" href="<%=ctx%>/settings.jsp"><%= esc(displayName) %></a>
          <a class="btn btn-sm btn-light ms-2"
             href="<%=ctx%>/auth/logout.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>">로그아웃</a>
        <%
          }
        %>
      </div>
    </div>
  </div>
</nav>

<div class="container my-4">
  <!-- 헤더 바 -->
  <div class="d-flex flex-wrap justify-content-between align-items-end mb-3 gap-2">
    <div class="d-flex align-items-center gap-2">
      <h3 class="fw-bold mb-0"><%=typeLabel%></h3>
      <span class="badge rounded-pill bg-success-subtle text-success-emphasis border border-success-subtle badge-type"><%=type%></span>
      <% if (!q.isEmpty()) { %><span class="search-chip">검색: "<%=esc(q)%>"</span><% } %>
    </div>
    <div class="d-flex align-items-center gap-2">
      <div class="page-ind">페이지 <strong><%=pageNo%></strong> / <%=totalPages%></div>
      <% if (canWrite) { %>
        <a class="btn btn-success" href="<%=ctx%>/write.jsp?type=<%=type%>"><i class="bi bi-pencil-square me-1"></i>글쓰기</a>
      <% } %>
    </div>
  </div>

  <!-- 검색/정렬 바 -->
  <form class="card mb-3 p-3" method="get" action="<%=ctx%>/boardList.jsp">
    <input type="hidden" name="type" value="<%=type%>">
    <div class="row g-2 align-items-center">
      <div class="col-12 col-md">
        <input class="form-control" type="search" name="q" placeholder="검색어를 입력하세요" value="<%=esc(q)%>">
      </div>
      <div class="col-auto">
        <select class="form-select" name="sort">
          <option value="recent" <%= "recent".equals(sort) ? "selected" : "" %>>최신순</option>
          <option value="views"  <%= "views".equals(sort)  ? "selected" : "" %>>조회순</option>
        </select>
      </div>
      <div class="col-auto">
        <select class="form-select" name="size">
          <option value="10" <%= size==10 ? "selected" : "" %>>10개</option>
          <option value="20" <%= size==20 ? "selected" : "" %>>20개</option>
          <option value="30" <%= size==30 ? "selected" : "" %>>30개</option>
        </select>
      </div>
      <div class="col-auto">
        <button class="btn btn-outline-success" type="submit"><i class="bi bi-search me-1"></i>검색</button>
      </div>
    </div>
  </form>

  <!-- 리스트 카드 -->
  <div class="card board-card">
    <div class="card-body p-0">
      <table class="table table-hover align-middle mb-0">
        <thead class="table-light">
        <tr>
          <th style="width:10%; text-align:center;">No</th>
          <th>제목</th>
          <th style="width:14%; text-align:center;">작성자</th>
          <th style="width:14%; text-align:center;">날짜</th>
          <th style="width:12%; text-align:center;">좋아요</th>
          <th style="width:12%; text-align:center;">조회</th>
        </tr>
        </thead>
        <tbody>
        <%
          if (rows.isEmpty()) {
        %>
          <tr><td colspan="6" class="text-center text-muted py-4">게시글이 없습니다.</td></tr>
        <%
          } else {
            for (java.util.Map<String,Object> r : rows) {
              int    pid   = (Integer) r.get("POST_ID");
              String title = (String)  r.get("TITLE");
              String wr    = (String)  r.get("WRITER");
              String dt    = (String)  r.get("DT");
              int    vws   = (Integer) r.get("VIEWS");
              int    likes = (Integer) r.get("LIKES");
              int    cmt   = (Integer) r.get("CMT");
        %>
          <tr>
            <td class="text-center"><%=pid%></td>
            <td>
              <a class="post-link" href="<%=ctx%>/postView.jsp?postId=<%=pid%>"><%=esc(title)%></a>
              <% if (cmt > 0) { %><span class="ms-1 text-muted">[<%=cmt%>]</span><% } %>
            </td>
            <td class="text-center"><%=esc(wr)%></td>
            <td class="text-center"><%=dt%></td>
            <td class="text-center">
              <span class="heart-chip"><i class="bi bi-heart-fill"></i><span><%=likes%></span></span>
            </td>
            <td class="text-center">
              <span class="view-chip"><i class="bi bi-eye"></i><span><%=vws%></span></span>
            </td>
          </tr>
        <%
            }
          }
        %>
        </tbody>
      </table>
    </div>
  </div>

  <!-- 페이지네이션 -->
  <%
    int window = 5;
    int start = Math.max(1, pageNo - window / 2);
    int end   = Math.min(totalPages, start + window - 1);
    if (end - start + 1 < window) start = Math.max(1, end - window + 1);

    String baseQS = "type=" + type + "&sort=" + sort + "&size=" + size
                  + (q.isEmpty() ? "" : "&q=" + URLEncoder.encode(q, "UTF-8"));
  %>
  <nav class="mt-3">
    <ul class="pagination justify-content-center">
      <li class="page-item <%=pageNo==1?"disabled":""%>">
        <a class="page-link" href="<%=ctx%>/boardList.jsp?<%=baseQS%>&page=1">«</a>
      </li>
      <li class="page-item <%=pageNo==1?"disabled":""%>">
        <a class="page-link" href="<%=ctx%>/boardList.jsp?<%=baseQS%>&page=<%=pageNo-1%>">‹</a>
      </li>
      <% for (int p = start; p <= end; p++) { %>
        <li class="page-item <%=p==pageNo?"active":""%>">
          <a class="page-link" href="<%=ctx%>/boardList.jsp?<%=baseQS%>&page=<%=p%>"><%=p%></a>
        </li>
      <% } %>
      <li class="page-item <%=pageNo==totalPages?"disabled":""%>">
        <a class="page-link" href="<%=ctx%>/boardList.jsp?<%=baseQS%>&page=<%=pageNo+1%>">›</a>
      </li>
      <li class="page-item <%=pageNo==totalPages?"disabled":""%>">
        <a class="page-link" href="<%=ctx%>/boardList.jsp?<%=baseQS%>&page=<%=totalPages%>">»</a>
      </li>
    </ul>
  </nav>
</div>

<footer class="py-4 text-center small text-muted">ⓒ 2025 영양제 커뮤니티</footer>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
