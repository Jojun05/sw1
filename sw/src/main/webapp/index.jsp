<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="JDBC.DBconnect" %>
<%@ page import="java.net.URLEncoder" %>

<%!
// ===== 유틸 =====
private String esc(String s){
  if (s == null) return "";
  return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
          .replace("\"","&quot;").replace("'","&#39;");
}
// 이니셜(첫 글자)
private String initial(String s){
  if (s == null) return "?";
  s = s.trim(); if (s.isEmpty()) return "?";
  return s.substring(0,1).toUpperCase();
}
// 제목 7글자 자르기(유니코드 안전)
private String cutWithEllipsis(String s, int limit){
  if (s == null) return "";
  s = s.trim();
  int len = s.codePointCount(0, s.length());
  if (len <= limit) return esc(s);
  int idx = s.offsetByCodePoints(0, limit);
  return esc(s.substring(0, idx)) + "...";
}
%>

<%
request.setCharacterEncoding("UTF-8");

// 세션
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin    = "ADMIN".equalsIgnoreCase(sessionRole);

// NAV 표기용
String displayName = (sessionName!=null && !sessionName.isBlank()) ? sessionName : sessionUser;
String badgeChar   = (displayName==null || displayName.isBlank()) ? "?" : (isAdmin ? "관" : initial(displayName));

// 컨텍스트/리다이렉트
String ctx = request.getContextPath();
String uri = request.getRequestURI();
String qs  = request.getQueryString();
String redirect = uri + (qs != null ? "?" + qs : "");

// 오늘 날짜(서버 기준)
String today = java.time.LocalDate.now().toString(); // YYYY-MM-DD

// 리스트 버퍼
StringBuilder noticeList = new StringBuilder();
StringBuilder freeList   = new StringBuilder();
StringBuilder reviewList = new StringBuilder();

Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

try {
  conn = DBconnect.getConnection();

  // 공통 SELECT (댓글/좋아요/조회 + 날짜/시간 따로)
  String commonSelect =
    "SELECT b.POST_ID, b.TITLE, b.WRITER, " +
    "       TO_CHAR(b.POST_DATE,'YYYY-MM-DD') AS DAY, " +
    "       TO_CHAR(b.POST_DATE,'HH24:MI')   AS TM, " +
    "       (SELECT COUNT(*) FROM POST_COMMENT pc WHERE pc.POST_ID = b.POST_ID) AS CMT, " +
    "       (SELECT COUNT(*) FROM POST_LIKE   pl WHERE pl.POST_ID = b.POST_ID) AS LIKES, " +
    "       NVL(b.VIEWS,0) AS VIEWS " +
    "  FROM BOARD b WHERE b.BOARD_TYPE=? ";

  // 공지: 최신순 5개
  String noticeSql = commonSelect + " ORDER BY b.POST_DATE DESC FETCH FIRST 5 ROWS ONLY";

  // 자유/후기: 좋아요 → 조회 → 최신 5개
  String hotSql    = commonSelect + " ORDER BY LIKES DESC, VIEWS DESC, b.POST_DATE DESC FETCH FIRST 5 ROWS ONLY";

  // ===== NOTICE =====
  ps = conn.prepareStatement(noticeSql);
  ps.setString(1, "NOTICE");
  rs = ps.executeQuery();
  while (rs.next()){
    String fullTitle = rs.getString("TITLE");
    int cmt = rs.getInt("CMT");
    String titleText = cutWithEllipsis(fullTitle, 7) + (cmt > 0 ? " <span class='cmt-count'>(" + cmt + ")</span>" : "");

    String writer = rs.getString("WRITER");
    String writerParam;
    try { writerParam = URLEncoder.encode(writer, "UTF-8"); } catch(Exception e){ writerParam = writer; }

    String day = rs.getString("DAY");
    String tm  = rs.getString("TM");
    String when = day.equals(today) ? tm : day;

    noticeList.append("<tr>")
      .append("<td class='col-title' data-label='제목'><a class='post-link' title='").append(esc(fullTitle)).append("' href='").append(ctx).append("/postView.jsp?postId=")
        .append(rs.getInt("POST_ID")).append("'>").append(titleText).append("</a></td>")
      .append("<td class='col-center col-author' data-label='작성자'>")
        .append("<a class='user-pill' href='").append(ctx).append("/profile.jsp?userId=").append(writerParam).append("'>")
          .append("<span class='avatar table-avatar' aria-hidden='true'>").append(esc(initial(writer))).append("</span>")
          .append("<span class='nickname'>").append(esc(writer)).append("</span>")
        .append("</a>")
      .append("</td>")
      .append("<td class='col-center col-date text-muted' data-label='날짜'>").append(when).append("</td>")
      .append("<td class='col-center col-like' data-label='좋아요'><span class='heart-chip'><i class='bi bi-heart-fill'></i><span>")
        .append(rs.getInt("LIKES")).append("</span></span></td>")
      .append("<td class='col-center col-views' data-label='조회'><span class='view-chip'><i class='bi bi-eye'></i><span>")
        .append(rs.getInt("VIEWS")).append("</span></span></td>")
    .append("</tr>");
  }
  rs.close(); ps.close();

  // ===== FREE =====
  ps = conn.prepareStatement(hotSql);
  ps.setString(1, "FREE");
  rs = ps.executeQuery();
  while (rs.next()){
    String fullTitle = rs.getString("TITLE");
    int cmt = rs.getInt("CMT");
    String titleText = cutWithEllipsis(fullTitle, 7) + (cmt > 0 ? " <span class='cmt-count'>(" + cmt + ")</span>" : "");

    String writer = rs.getString("WRITER");
    String writerParam;
    try { writerParam = URLEncoder.encode(writer, "UTF-8"); } catch(Exception e){ writerParam = writer; }

    String day = rs.getString("DAY");
    String tm  = rs.getString("TM");
    String when = day.equals(today) ? tm : day;

    freeList.append("<tr>")
      .append("<td class='col-title' data-label='제목'><a class='post-link' title='").append(esc(fullTitle)).append("' href='").append(ctx).append("/postView.jsp?postId=")
        .append(rs.getInt("POST_ID")).append("'>").append(titleText).append("</a></td>")
      .append("<td class='col-center col-author' data-label='작성자'>")
        .append("<a class='user-pill' href='").append(ctx).append("/profile.jsp?userId=").append(writerParam).append("'>")
          .append("<span class='avatar table-avatar' aria-hidden='true'>").append(esc(initial(writer))).append("</span>")
          .append("<span class='nickname'>").append(esc(writer)).append("</span>")
        .append("</a>")
      .append("</td>")
      .append("<td class='col-center col-date text-muted' data-label='날짜'>").append(when).append("</td>")
      .append("<td class='col-center col-like' data-label='좋아요'><span class='heart-chip'><i class='bi bi-heart-fill'></i><span>")
        .append(rs.getInt("LIKES")).append("</span></span></td>")
      .append("<td class='col-center col-views' data-label='조회'><span class='view-chip'><i class='bi bi-eye'></i><span>")
        .append(rs.getInt("VIEWS")).append("</span></span></td>")
    .append("</tr>");
  }
  rs.close(); ps.close();

  // ===== REVIEW =====
  ps = conn.prepareStatement(hotSql);
  ps.setString(1, "REVIEW");
  rs = ps.executeQuery();
  while (rs.next()){
    String fullTitle = rs.getString("TITLE");
    int cmt = rs.getInt("CMT");
    String titleText = cutWithEllipsis(fullTitle, 7) + (cmt > 0 ? " <span class='cmt-count'>(" + cmt + ")</span>" : "");

    String writer = rs.getString("WRITER");
    String writerParam;
    try { writerParam = URLEncoder.encode(writer, "UTF-8"); } catch(Exception e){ writerParam = writer; }

    String day = rs.getString("DAY");
    String tm  = rs.getString("TM");
    String when = day.equals(today) ? tm : day;

    reviewList.append("<tr>")
      .append("<td class='col-title' data-label='제목'><a class='post-link' title='").append(esc(fullTitle)).append("' href='").append(ctx).append("/postView.jsp?postId=")
        .append(rs.getInt("POST_ID")).append("'>").append(titleText).append("</a></td>")
      .append("<td class='col-center col-author' data-label='작성자'>")
        .append("<a class='user-pill' href='").append(ctx).append("/profile.jsp?userId=").append(writerParam).append("'>")
          .append("<span class='avatar table-avatar' aria-hidden='true'>").append(esc(initial(writer))).append("</span>")
          .append("<span class='nickname'>").append(esc(writer)).append("</span>")
        .append("</a>")
      .append("</td>")
      .append("<td class='col-center col-date text-muted' data-label='날짜'>").append(when).append("</td>")
      .append("<td class='col-center col-like' data-label='좋아요'><span class='heart-chip'><i class='bi bi-heart-fill'></i><span>")
        .append(rs.getInt("LIKES")).append("</span></span></td>")
      .append("<td class='col-center col-views' data-label='조회'><span class='view-chip'><i class='bi bi-eye'></i><span>")
        .append(rs.getInt("VIEWS")).append("</span></span></td>")
    .append("</tr>");
  }
  rs.close(); ps.close();

} catch(Exception e){
  e.printStackTrace();
} finally {
  try{ if (rs!=null) rs.close(); }catch(Exception ig){}
  try{ if (ps!=null) ps.close(); }catch(Exception ig){}
  try{ if (conn!=null) conn.close(); }catch(Exception ig){}
}
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>영양제 커뮤니티 - 메인</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">

<style>
  :root{
    --brand-900:#1b5e20; --brand-700:#2e7d32; --brand-600:#388e3c; --brand-500:#43a047;
    --ink-900:#1f2937; --ink-700:#475569; --ink-500:#6b7280;
    --bg:#f5faf6; --card:#fff; --card-shadow:0 10px 24px rgba(0,0,0,.05); --radius:16px;
  }
  html { font-size:17px; }
  body{
    background:var(--bg);
    font-family:'Noto Sans KR',system-ui,Segoe UI,Roboto,sans-serif;
    color:var(--ink-900);
    -webkit-font-smoothing:antialiased; -moz-osx-font-smoothing:grayscale;
  }

  /* NAV */
  .navbar{ background:linear-gradient(90deg, var(--brand-500), var(--brand-700)); }
  .navbar-brand{ font-weight:800; letter-spacing:.2px; }

  /* ✅ 보드리스트와 동일한 NAV 프로필 스타일 */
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

  /* 아바타(테이블) */
  .avatar{
    width:28px; height:28px; border-radius:999px;
    display:inline-flex; align-items:center; justify-content:center;
    font-size:.9rem; font-weight:800; letter-spacing:.2px; color:#fff;
    background: linear-gradient(135deg, #34d399, #10b981);
    box-shadow: inset 0 0 0 2px rgba(255,255,255,.15);
  }
  .table-avatar{ width:24px; height:24px; font-size:.8rem; }

  /* 작성자 pill */
  .user-pill{
    display:inline-flex; align-items:center; gap:8px;
    padding:4px 10px; border-radius:999px;
    background:#f1f5f9; color:inherit; text-decoration:none;
    transition: background .2s ease;
  }
  .user-pill:hover{ background:#e2e8f0; text-decoration:none; }
  .nickname{ white-space:nowrap; } /* 전체 노출(줄바꿈/잘림 없음) */

  /* Cards */
  .board-card{ border:0; border-radius:var(--radius); box-shadow:var(--card-shadow); overflow:hidden; background:var(--card); }
  .board-card .card-header{
    background:var(--card); border:0; border-bottom:1px solid rgba(0,0,0,.06);
    font-weight:800; color:var(--brand-700);
  }

  /* Table */
  .table-fixed{ table-layout:auto; width:100%; } /* 작성자 길이에 맞게 확장 */
  .table thead th{ font-weight:700; color:var(--ink-700); border-top:0; }
  .table td, .table th{ vertical-align:middle; font-size:.96rem; padding:.85rem .8rem; }
  .table-hover>tbody>tr:hover{ background:#f4fbf6; }

  /* 칼럼 가이드(작성자는 auto) */
  .col-title { width:55%; text-align:left; }
  .col-date  { width:12%; white-space:nowrap; text-align:center; }
  .col-like  { width:8%;  white-space:nowrap; text-align:center; }
  .col-views { width:8%;  white-space:nowrap; text-align:center; }
  .col-author{ white-space:nowrap; text-align:center; }

  .board-card .table a{ color:var(--ink-900); text-decoration:none; }
  .board-card .table a.post-link{ color:var(--brand-700); font-weight:700; }
  .board-card .table a:hover{ color:var(--brand-900); text-decoration:underline; }

  .cmt-count{ color:var(--brand-600); font-weight:800; }

  .heart-chip, .view-chip{
    display:inline-flex; align-items:center; gap:.25rem;
    padding:.15rem .55rem; border-radius:999px; font-weight:700; font-size:.85rem;
    line-height:1; vertical-align:middle; white-space:nowrap;
  }
  .heart-chip{ background:#fde7ef; color:#e11d48; }
  .view-chip{  background:#f1f5f9; color:#334155; }

  /* 링크 카드 */
  .link-card{ border:0; border-radius:18px; overflow:hidden; box-shadow:var(--card-shadow); background:#fff; }
  a.link-cover{ display:block; position:relative; width:100%; aspect-ratio:16 / 9; background:#f3f4f6; overflow:hidden; }
  a.link-cover img{ width:100%; height:100%; object-fit:cover; display:block; transition: transform .6s ease; }
  .link-card:hover a.link-cover img{ transform: scale(1.05); }
  .link-desc{ color:var(--ink-500); }

  @media (max-width:576px){
    .table thead { display:none; }
    .table tr{ display:block; padding:.9rem 1rem; border-bottom:1px solid #eef2f7; }
    .table td{ display:flex; justify-content:space-between; align-items:center; gap:12px; padding:.35rem 0; font-size:.98rem; }
    .table td::before{ content: attr(data-label); font-weight:700; color:var(--ink-700); white-space:nowrap; }
    .col-title{ justify-content:flex-start; }
  }
</style>
</head>
<body>

<!-- NAV (보드리스트와 동일한 아바타/이름 표기 & 관리자 '관') -->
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
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>" class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>" class="btn btn-sm btn-outline-light">회원가입</a>
        <%
          } else {
        %>
          <a class="nav-avatar me-2" href="<%=ctx%>/settings.jsp" title="내 계정"><%= esc(badgeChar) %></a>
          <a class="nav-name text-decoration-none" href="<%=ctx%>/settings.jsp"><%= esc(displayName) %></a>
          <a href="<%=ctx%>/auth/logout.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>" class="btn btn-sm btn-light ms-2">로그아웃</a>
        <%
          }
        %>
      </div>
    </div>
  </div>
</nav>

<!-- HERO (Bootstrap 카드 스타일, 밝은 톤) -->
<div class="container my-4">
  <div class="card border-0 rounded-4 bg-success-subtle">
    <div class="card-body p-4 p-md-5">
      <h2 class="fw-bold mb-2 text-success-emphasis">건강한 루틴을 위한 커뮤니티</h2>
      <p class="mb-0 text-secondary">영양제 후기, 질문, 공지사항을 한 곳에서 확인하세요.</p>
    </div>
  </div>
</div>

<!-- SEARCH -->
<div class="container search-wrap px-3">
  <form class="row g-2" action="<%=ctx%>/search.jsp" method="get" role="search" aria-label="게시글 검색">
    <div class="col-12 col-md">
      <input class="form-control" type="search" name="q" placeholder="검색어를 입력하세요" aria-label="검색어를 입력하세요" required>
    </div>
    <div class="col-6 col-md-3">
      <select class="form-select" name="type" aria-label="게시판 선택">
        <option value="ALL" selected>전체 게시판</option>
        <option value="NOTICE">공지사항</option>
        <option value="FREE">자유게시판</option>
        <option value="REVIEW">후기게시판</option>
      </select>
    </div>
    <div class="col-6 col-md-auto">
      <button class="btn btn-success w-100" type="submit"><i class="bi bi-search me-1"></i> 검색</button>
    </div>
  </form>
</div>

<!-- MAIN GRID -->
<div class="container">
  <div class="row g-4">

    <!-- 공지사항 -->
    <div class="col-12">
      <div class="card board-card">
        <div class="card-header">
          📢 공지사항
          <a href="<%=ctx%>/boardList.jsp?type=NOTICE" class="btn btn-sm btn-outline-success float-end">더보기 <i class="bi bi-chevron-right ms-1"></i></a>
        </div>
        <div class="card-body p-0">
          <table class="table table-hover table-sm mb-0 align-middle table-fixed">
            <thead class="table-light">
              <tr>
                <th class="col-title">제목</th>
                <th class="col-author">작성자</th>
                <th class="col-date">날짜</th>
                <th class="col-like text-nowrap">좋아요</th>
                <th class="col-views text-nowrap">조회</th>
              </tr>
            </thead>
            <tbody>
              <%= noticeList.length() > 0 ? noticeList.toString()
                  : "<tr><td colspan='5' class='text-center text-muted py-4'>공지사항이 없습니다.</td></tr>" %>
            </tbody>
          </table>
        </div>
      </div>
    </div>

    <!-- 자유게시판 -->
    <div class="col-12 col-lg-6">
      <div class="card board-card">
        <div class="card-header">
          💬 자유게시판
          <a href="<%=ctx%>/boardList.jsp?type=FREE" class="btn btn-sm btn-outline-success float-end">더보기 <i class="bi bi-chevron-right ms-1"></i></a>
        </div>
        <div class="card-body p-0">
          <table class="table table-hover table-sm mb-0 align-middle table-fixed">
            <thead class="table-light">
              <tr>
                <th class="col-title">제목</th>
                <th class="col-author">작성자</th>
                <th class="col-date">날짜</th>
                <th class="col-like text-nowrap">좋아요</th>
                <th class="col-views text-nowrap">조회</th>
              </tr>
            </thead>
            <tbody>
              <%= freeList.length() > 0 ? freeList.toString()
                  : "<tr><td colspan='5' class='text-center text-muted py-4'>게시글이 없습니다.</td></tr>" %>
            </tbody>
          </table>
        </div>
      </div>
    </div>

    <!-- 후기게시판 -->
    <div class="col-12 col-lg-6">
      <div class="card board-card">
        <div class="card-header">
          ⭐ 후기게시판
          <a href="<%=ctx%>/boardList.jsp?type=REVIEW" class="btn btn-sm btn-outline-success float-end">더보기 <i class="bi bi-chevron-right ms-1"></i></a>
        </div>
        <div class="card-body p-0">
          <table class="table table-hover table-sm mb-0 align-middle table-fixed">
            <thead class="table-light">
              <tr>
                <th class="col-title">제목</th>
                <th class="col-author">작성자</th>
                <th class="col-date">날짜</th>
                <th class="col-like text-nowrap">좋아요</th>
                <th class="col-views text-nowrap">조회</th>
              </tr>
            </thead>
            <tbody>
              <%= reviewList.length() > 0 ? reviewList.toString()
                  : "<tr><td colspan='5' class='text-center text-muted py-4'>게시글이 없습니다.</td></tr>" %>
            </tbody>
          </table>
        </div>
      </div>
    </div>

  </div>

  <!-- 유용한 링크 -->
  <div class="row g-4 mt-2 mb-5">
    <div class="col-12 col-md-6 col-lg-4">
      <div class="card link-card h-100">
        <a href="https://kr.iherb.com" target="_blank" rel="noopener" class="link-cover" aria-label="iHerb 바로가기">
          <img src="https://www.moduba.com/wp-content/uploads/2024/09/iherb-350x350.png" alt="iHerb 대표 이미지">
        </a>
        <div class="card-body">
          <h5 class="card-title fw-bold mb-1">iHerb</h5>
          <p class="link-desc mb-3">해외 영양제 쇼핑몰, 다양한 브랜드와 정기 세일</p>
          <a href="https://kr.iherb.com" target="_blank" rel="noopener" class="btn btn-success w-100">방문하기 <i class="bi bi-box-arrow-up-right ms-1"></i></a>
        </div>
      </div>
    </div>
    <div class="col-12 col-md-6 col-lg-4">
      <div class="card link-card h-100">
        <a href="https://www.coupang.com" target="_blank" rel="noopener" class="link-cover" aria-label="쿠팡 바로가기">
          <img src="https://news.coupang.com/wp-content/uploads/2023/01/coupang-bi-brand-logo-230109-01.jpg" alt="쿠팡 대표 이미지">
        </a>
        <div class="card-body">
          <h5 class="card-title fw-bold mb-1">쿠팡</h5>
          <p class="link-desc mb-3">로켓배송으로 빠르게 받아보는 건강식품</p>
          <a href="https://www.coupang.com" target="_blank" rel="noopener" class="btn btn-success w-100">방문하기 <i class="bi bi-box-arrow-up-right ms-1"></i></a>
        </div>
      </div>
    </div>
    <div class="col-12 col-md-6 col-lg-4">
      <div class="card link-card h-100">
        <a href="https://yakssamall.com/" target="_blank" rel="noopener" class="link-cover" aria-label="약싸몰 바로가기">
          <img src="https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcQjXAWLfKQtsOI-Xe9O7bCxRl2LLLEQ8YiJww&s" alt="약싸몰 대표 이미지">
        </a>
        <div class="card-body">
          <h5 class="card-title fw-bold mb-1">약싸몰</h5>
          <p class="link-desc mb-3">국내 영양제 특가 모음</p>
          <a href="https://yakssamall.com/" target="_blank" rel="noopener" class="btn btn-success w-100">방문하기 <i class="bi bi-box-arrow-up-right ms-1"></i></a>
        </div>
      </div>
    </div>
  </div>
</div>

<footer class="py-4 text-center">
  <small>ⓒ 2025 영양제 커뮤니티</small>
</footer>

<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
