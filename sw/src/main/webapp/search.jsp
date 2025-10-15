<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="JDBC.DBconnect" %>
<%@ page import="java.net.URLEncoder" %>

<%!
/* HTML 이스케이프 */
private String esc(String s){
  if (s == null) return "";
  return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
          .replace("\"","&quot;").replace("'","&#39;");
}
/* 표시용 이니셜(첫 글자) */
private String initial(String s){
  if (s == null) return "?";
  s = s.trim(); if (s.isEmpty()) return "?";
  return s.substring(0,1).toUpperCase();
}
/* 한국어 조사(Stopwords) */
private static final java.util.Set<String> STOPWORDS =
  new java.util.HashSet<>(java.util.Arrays.asList(
    "은","는","이","가","을","를","에","에서","에게","의",
    "와","과","로","으로","도","만","까지","부터",
    "보다","처럼","및","랑","이랑","하고","께","뿐","마다"
  ));
%>

<%
request.setCharacterEncoding("UTF-8");

String ctx = request.getContextPath();

// 세션 (헤더용)
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin = "ADMIN".equalsIgnoreCase(sessionRole);

// 현재 페이지 전체 경로(로그인/로그아웃 redirect 용)
String selfRedirect = request.getRequestURI() + (request.getQueryString()==null ? "" : "?" + request.getQueryString());

// 네비게이션에 표기할 이름/아바타 글자
String displayName = (sessionName!=null && !sessionName.isBlank()) ? sessionName : sessionUser;
String badgeChar   = (displayName==null || displayName.isBlank()) ? "?" : (isAdmin ? "관" : initial(displayName));

// 파라미터
String qRaw      = request.getParameter("q");      // 검색어(원본)
String type      = request.getParameter("type");   // FREE/REVIEW/NOTICE/""/ALL
String pageParam = request.getParameter("page");   // 페이지 번호
String sort      = request.getParameter("sort");   // 최신/조회

int pageNo = 1;
try { if (pageParam != null) pageNo = Integer.parseInt(pageParam); } catch(Exception ignore){}
if (pageNo < 1) pageNo = 1;

int pageSize = 10;
int offset   = (pageNo - 1) * pageSize;

/* ===== 검색어 정리: 공백으로 토큰화 → 조사 제거 → 2글자 이상만 채택 ===== */
String qShown = (qRaw == null) ? "" : qRaw.trim(); // 입력값 그대로(화면 표시/링크용)
String[] rawTokens = (qShown.isEmpty() ? new String[0] : qShown.split("\\s+"));
java.util.List<String> terms = new java.util.ArrayList<>();
for (String t : rawTokens){
  if (t == null) continue;
  t = t.trim();
  if (t.length() >= 2 && !STOPWORDS.contains(t)) {
    terms.add(t);
  }
}
// 검색어가 있었는데, 조사/한글자 제거 후 남은 키워드가 없으면 중단
if (!qShown.isEmpty() && terms.isEmpty()){
  out.println("<script>alert('검색어는 조사 제외 2글자 이상으로 입력해주세요.\\n예) 비타민C, 루테인 후기'); history.back();</script>");
  return;
}
boolean hasQ = !terms.isEmpty();

// "전체" 판단
boolean isAll        = (type == null || type.isBlank() || "ALL".equalsIgnoreCase(type));
boolean filterByType = !isAll;

// 정렬(옵션): 기본 최신순
String orderBy = "POST_DATE DESC";
if ("views".equalsIgnoreCase(sort)) {
  orderBy = "VIEWS DESC, POST_DATE DESC";
}

// 총 개수/목록 쿼리
int totalCount = 0;
int totalPages = 1;

Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

StringBuilder rows = new StringBuilder();

try {
  conn = DBconnect.getConnection();

  /* ---------- 총 개수 ---------- */
  StringBuilder cntSql = new StringBuilder();
  cntSql.append("SELECT COUNT(*) FROM BOARD WHERE 1=1 ");
  if (filterByType) { cntSql.append("AND BOARD_TYPE = ? "); }
  if (hasQ) {
    for (int i=0;i<terms.size();i++){
      cntSql.append(" AND (TITLE LIKE ? OR CONTENT LIKE ?) "); // WRITER 제외
    }
  }

  ps = conn.prepareStatement(cntSql.toString());
  int idx = 1;
  if (filterByType) { ps.setString(idx++, type); }
  if (hasQ) {
    for (String t : terms){
      String like = "%" + t + "%";
      ps.setString(idx++, like);
      ps.setString(idx++, like);
    }
  }
  rs = ps.executeQuery();
  if (rs.next()) totalCount = rs.getInt(1);
  rs.close(); ps.close();

  if (totalCount < 0) totalCount = 0;
  totalPages = Math.max(1, (int)Math.ceil(totalCount / (double)pageSize));
  if (pageNo > totalPages) { pageNo = totalPages; offset = (pageNo - 1) * pageSize; }

  /* ---------- 목록 ---------- */
  StringBuilder listSql = new StringBuilder();
  listSql.append("SELECT POST_ID, BOARD_TYPE, TITLE, WRITER, ");
  listSql.append("       TO_CHAR(POST_DATE,'YYYY-MM-DD') AS DT, ");
  listSql.append("       0 AS LIKES, NVL(VIEWS,0) AS VIEWS ");
  listSql.append("  FROM BOARD WHERE 1=1 ");
  if (filterByType) { listSql.append("AND BOARD_TYPE = ? "); }
  if (hasQ) {
    for (int i=0;i<terms.size();i++){
      listSql.append(" AND (TITLE LIKE ? OR CONTENT LIKE ?) "); // WRITER 제외
    }
  }
  listSql.append(" ORDER BY ").append(orderBy);
  listSql.append(" OFFSET ? ROWS FETCH NEXT ? ROWS ONLY");

  ps = conn.prepareStatement(listSql.toString());
  idx = 1;
  if (filterByType) { ps.setString(idx++, type); }
  if (hasQ) {
    for (String t : terms){
      String like = "%" + t + "%";
      ps.setString(idx++, like);
      ps.setString(idx++, like);
    }
  }
  ps.setInt(idx++, offset);
  ps.setInt(idx++, pageSize);

  rs = ps.executeQuery();
  while (rs.next()) {
    int pid       = rs.getInt("POST_ID");
    String btype  = rs.getString("BOARD_TYPE");
    String title  = esc(rs.getString("TITLE"));
    String writer = esc(rs.getString("WRITER"));
    String dt     = rs.getString("DT");
    int likes     = rs.getInt("LIKES");
    int views     = rs.getInt("VIEWS");

    String badge;
    if ("NOTICE".equalsIgnoreCase(btype))      badge = "<span class='badge text-bg-danger'>공지</span>";
    else if ("REVIEW".equalsIgnoreCase(btype)) badge = "<span class='badge text-bg-warning'>후기</span>";
    else                                       badge = "<span class='badge text-bg-success'>자유</span>";

    rows.append("<tr>")
        .append("<td class='text-truncate fw-semibold' style='max-width:520px;'>")
          .append("<span class='me-1'>").append(badge).append("</span>")
          .append("<a class='post-link' href='").append(ctx).append("/postView.jsp?postId=").append(pid).append("'>")
          .append(title).append("</a></td>")
        .append("<td class='text-center text-muted'>").append(writer).append("</td>")
        .append("<td class='text-center text-muted'>").append(dt).append("</td>")
        .append("<td class='text-center'>").append(likes).append("</td>")
        .append("<td class='text-center'>").append(views).append("</td>")
        .append("</tr>");
  }
  rs.close(); ps.close();

} catch (Exception e) {
  e.printStackTrace();
} finally {
  try { if (rs != null) rs.close(); } catch(Exception ignore){}
  try { if (ps != null) ps.close(); } catch(Exception ignore){}
  try { if (conn != null) conn.close(); } catch(Exception ignore){}
}

/* 페이지 링크용 파라미터(사용자 입력 원문 qShown을 유지) */
String qEnc = qShown.isEmpty() ? "" : URLEncoder.encode(qShown, "UTF-8");
String typeForLink = filterByType ? type : ""; // 전체라면 빈 값
String sortForLink = (sort==null?"":sort);
String baseLink = ctx + "/search.jsp?q=" + qEnc + "&type=" + (typeForLink==null?"":URLEncoder.encode(typeForLink,"UTF-8"))
                + (sortForLink.isEmpty() ? "" : "&sort=" + URLEncoder.encode(sortForLink,"UTF-8"))
                + "&page=";
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>검색 결과 - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
  :root{
    --brand-900:#1b5e20; --brand-700:#2e7d32; --brand-500:#43a047;
    --mint-50:#f4fbf6; --bg:#f6f8fb;
    --ink-900:#1f2937; --ink-700:#475569;
    --radius:16px; --shadow:0 12px 28px rgba(0,0,0,.06);
  }
  body{ background:var(--bg); color:var(--ink-900); font-family:'Noto Sans KR',system-ui,Segoe UI,Roboto,sans-serif; }
  .navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
  .navbar-brand{ font-weight:800; letter-spacing:.2px; }

  /* 아바타/이름 */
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
  .nav-name{ color:#fff!important; font-weight:700; margin-left:.5rem; text-decoration:none; }

  .search-wrap{ max-width:920px; margin:22px auto; }
  .search-wrap .form-control,.search-wrap .form-select{ height:44px; border-radius:12px; }
  .search-wrap .btn{ height:44px; border-radius:12px; }
  .card{ border:0; border-radius:var(--radius); box-shadow:var(--shadow); }
  .card-header{ background:#fff; border-bottom:1px solid rgba(0,0,0,.06); font-weight:800; color:var(--brand-700); }
  .table thead th{ font-weight:700; color:var(--ink-700); border-top:0; }
  .table td,.table th{ vertical-align:middle; }
  .post-link{ color:var(--brand-700); text-decoration:none; }
  .post-link:hover{ color:var(--brand-900); text-decoration:underline; }

  @media (max-width:576px){
    .table thead{ display:none; }
    .table tr{ display:block; padding:.9rem 1rem; border-bottom:1px solid #eef2f7; }
    .table td{ display:flex; justify-content:space-between; gap:12px; padding:.35rem 0; }
    .table td::before{ content: attr(data-label); font-weight:700; color:var(--ink-700); }
  }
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
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지사항</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=FREE">자유게시판</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기게시판</a></li>
      </ul>

      <div class="d-flex align-items-center ms-auto">
        <%
          if (sessionUser == null) {
        %>
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%= URLEncoder.encode(selfRedirect, "UTF-8") %>" class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp?redirect=<%= URLEncoder.encode(selfRedirect, "UTF-8") %>" class="btn btn-sm btn-outline-light">회원가입</a>
        <%
          } else {
        %>
          <!-- 프로필(아바타 + 이름) -->
          <a class="nav-avatar me-2" href="<%=ctx%>/settings.jsp" title="내 계정"><%= esc(badgeChar) %></a>
          <a class="nav-name" href="<%=ctx%>/settings.jsp"><%= esc(displayName) %></a>
          <a href="<%=ctx%>/auth/logout.jsp?redirect=<%= URLEncoder.encode(selfRedirect, "UTF-8") %>" class="btn btn-sm btn-light ms-2">로그아웃</a>
        <%
          }
        %>
      </div>
    </div>
  </div>
</nav>

<!-- SEARCH BAR -->
<div class="container search-wrap px-3">
  <form class="row g-2" method="get" action="<%=ctx%>/search.jsp" role="search">
    <div class="col-12 col-md-6">
      <input type="text" name="q" value="<%= esc(qShown) %>" class="form-control"
             placeholder="검색어(조사 제외 2글자 이상)를 입력하세요" required>
    </div>
    <div class="col-6 col-md-3">
      <select name="type" class="form-select">
        <option value=""       <%= (isAll ? "selected" : "") %>>전체 게시판</option>
        <option value="NOTICE" <%= ("NOTICE".equalsIgnoreCase(type) ? "selected" : "") %>>공지사항</option>
        <option value="FREE"   <%= ("FREE".equalsIgnoreCase(type)   ? "selected" : "") %>>자유게시판</option>
        <option value="REVIEW" <%= ("REVIEW".equalsIgnoreCase(type) ? "selected" : "") %>>후기게시판</option>
      </select>
    </div>
    <div class="col-6 col-md-2">
      <select name="sort" class="form-select">
        <option value=""        <%= (sort==null || sort.isBlank() ? "selected" : "") %>>최신순</option>
        <option value="views"   <%= ("views".equalsIgnoreCase(sort) ? "selected" : "") %>>조회수순</option>
      </select>
    </div>
    <div class="col-12 col-md-1">
      <button class="btn btn-success w-100" type="submit"><i class="bi bi-search"></i></button>
    </div>
  </form>
</div>

<!-- RESULT LIST -->
<div class="container">
  <div class="card">
    <div class="card-header">
      검색 결과 <span class="text-success"><%= totalCount %></span>건
    </div>
    <div class="card-body p-0">
      <table class="table table-hover table-sm mb-0 align-middle">
        <thead class="table-light">
          <tr>
            <th style="width:60%;">제목</th>
            <th class="text-center" style="width:15%;">작성자</th>
            <th class="text-center" style="width:10%;">날짜</th>
            <th class="text-center" style="width:7.5%;">좋아요</th>
            <th class="text-center" style="width:7.5%;">조회</th>
          </tr>
        </thead>
        <tbody>
          <%= rows.length() > 0 ? rows.toString()
              : "<tr><td colspan='5' class='text-center text-muted py-4'>검색 결과가 없습니다.</td></tr>" %>
        </tbody>
      </table>
    </div>
  </div>

  <!-- PAGINATION -->
  <%
    int block = 5;
    int start = Math.max(1, pageNo - block/2);
    int end   = Math.min(totalPages, start + block - 1);
    if (end - start + 1 < block) start = Math.max(1, end - block + 1);
  %>
  <nav aria-label="페이지 탐색" class="mt-3">
    <ul class="pagination justify-content-center">
      <li class="page-item <%= (pageNo==1 ? "disabled" : "") %>">
        <a class="page-link" href="<%= baseLink %><%= (pageNo-1) %>" aria-label="이전">
          <span aria-hidden="true">&laquo;</span>
        </a>
      </li>
      <% for (int i=start; i<=end; i++){ %>
        <li class="page-item <%= (i==pageNo ? "active" : "") %>">
          <a class="page-link" href="<%= baseLink %><%= i %>"><%= i %></a>
        </li>
      <% } %>
      <li class="page-item <%= (pageNo==totalPages ? "disabled" : "") %>">
        <a class="page-link" href="<%= baseLink %><%= (pageNo+1) %>" aria-label="다음">
          <span aria-hidden="true">&raquo;</span>
        </a>
      </li>
    </ul>
  </nav>
</div>

<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
