<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="JDBC.DBconnect" %>
<%@ page import="java.net.URLEncoder" %>

<%!
/* HTML escape */
private String esc(String s){
  if (s == null) return "";
  return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
          .replace("\"","&quot;").replace("'","&#39;");
}
/* 이니셜 */
private String initial(String s){
  if (s == null || s.trim().isEmpty()) return "?";
  return s.trim().substring(0,1).toUpperCase();
}
%>

<%
request.setCharacterEncoding("UTF-8");

String ctx = request.getContextPath();
String sessionUser  = (String) session.getAttribute("userId");
String sessionName  = (String) session.getAttribute("userName");
String sessionRole  = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin     = "admin".equalsIgnoreCase(String.valueOf(sessionUser)) ||
                      "ADMIN".equalsIgnoreCase(sessionRole);

/* NAV 표시용 */
String displayName  = (sessionName != null && !sessionName.isBlank()) ? sessionName : sessionUser;
String badgeChar    = isAdmin ? "관" : initial(displayName);

/* 로그인 가드 */
String currentUrl = request.getRequestURI() + (request.getQueryString()==null?"":"?"+request.getQueryString());
if (sessionUser == null){
  response.sendRedirect(ctx + "/auth/login.jsp?redirect=" + URLEncoder.encode(currentUrl,"UTF-8"));
  return;
}

/* 모드: new | edit */
String mode = request.getParameter("mode");
if (mode == null || mode.isBlank()) mode = "new";

/* 공통 입력값(초기값) */
String type    = request.getParameter("type");   // NOTICE/FREE/REVIEW
String title   = "";
String content = "";
int    postId  = 0;

/* --------- GET: edit이면 기존 데이터 불러오기 --------- */
if (!"POST".equalsIgnoreCase(request.getMethod())) {
  if ("edit".equalsIgnoreCase(mode)) {
    try { postId = Integer.parseInt(request.getParameter("postId")); } catch(Exception ignore){}
    if (postId <= 0){
      out.println("<script>alert('잘못된 접근입니다.'); location.href='"+ctx+"/index.jsp';</script>");
      return;
    }

    try (Connection c = DBconnect.getConnection();
         PreparedStatement p = c.prepareStatement(
           "SELECT BOARD_TYPE, TITLE, CONTENT, WRITER FROM BOARD WHERE POST_ID=?")) {
      p.setInt(1, postId);
      try (ResultSet r = p.executeQuery()) {
        if (r.next()){
          type    = r.getString("BOARD_TYPE");
          title   = r.getString("TITLE");
          content = r.getString("CONTENT");
          String writer = r.getString("WRITER");
          // 권한 체크
          if (!(isAdmin || (sessionUser != null && sessionUser.equals(writer)))){
            out.println("<script>alert('수정 권한이 없습니다.'); history.back();</script>");
            return;
          }
        } else {
          out.println("<script>alert('게시글을 찾을 수 없습니다.'); history.back();</script>");
          return;
        }
      }
    } catch(Exception e){
      e.printStackTrace();
      out.println("<script>alert('데이터 조회 중 오류'); history.back();</script>");
      return;
    }
  } else {
    // new 기본 게시판 타입 없으면 FREE
    if (type == null || type.isBlank()) type = "FREE";
  }
}

/* --------- POST: 저장 처리 (INSERT/UPDATE) --------- */
if ("POST".equalsIgnoreCase(request.getMethod())) {
  mode    = request.getParameter("mode"); if (mode==null) mode="new";
  type    = request.getParameter("type");
  title   = request.getParameter("title");
  content = request.getParameter("content");

  // 공지 작성 제한
  if ("NOTICE".equalsIgnoreCase(type) && !isAdmin){
    out.println("<script>alert('공지사항은 관리자만 작성할 수 있습니다.'); history.back();</script>");
    return;
  }

  // 기본 검증
  if (type==null || type.isBlank() || title==null || title.isBlank() || content==null || content.isBlank()){
    out.println("<script>alert('입력값을 확인하세요.'); history.back();</script>");
    return;
  }

  Connection c = null;
  PreparedStatement p = null;
  ResultSet r = null;

  try {
    c = DBconnect.getConnection();

    if ("edit".equalsIgnoreCase(mode)) {
      try { postId = Integer.parseInt(request.getParameter("postId")); } catch(Exception ignore){}
      if (postId <= 0){
        out.println("<script>alert('잘못된 접근입니다.(postId)'); history.back();</script>");
        return;
      }

      // 권한 확인
      String writer = null;
      try (PreparedStatement p2 = c.prepareStatement("SELECT WRITER FROM BOARD WHERE POST_ID=?")) {
        p2.setInt(1, postId);
        try (ResultSet r2 = p2.executeQuery()) {
          if (r2.next()) writer = r2.getString("WRITER");
        }
      }
      if (!(isAdmin || (sessionUser!=null && sessionUser.equals(writer)))){
        out.println("<script>alert('수정 권한이 없습니다.'); history.back();</script>");
        return;
      }

      // UPDATE
      p = c.prepareStatement("UPDATE BOARD SET BOARD_TYPE=?, TITLE=?, CONTENT=? WHERE POST_ID=?");
      p.setString(1, type);
      p.setString(2, title);
      p.setString(3, content);
      p.setInt(4, postId);
      int updated = p.executeUpdate();
      if (updated > 0){
        response.sendRedirect(ctx + "/postView.jsp?postId=" + postId);
        return;
      } else {
        out.println("<script>alert('수정 실패'); history.back();</script>");
        return;
      }

    } else {
      // INSERT (간단한 MAX+1 방식)
      int newId = 0;
      try (PreparedStatement p3 = c.prepareStatement("SELECT NVL(MAX(POST_ID),0)+1 FROM BOARD");
           ResultSet r3 = p3.executeQuery()){
        if (r3.next()) newId = r3.getInt(1);
      }

      p = c.prepareStatement(
        "INSERT INTO BOARD (POST_ID, BOARD_TYPE, TITLE, WRITER, CONTENT, POST_DATE, VIEWS) " +
        "VALUES (?,?,?,?,?, SYSDATE, 0)");
      p.setInt(1, newId);
      p.setString(2, type);
      p.setString(3, title);
      p.setString(4, sessionUser);
      p.setString(5, content);

      int inserted = p.executeUpdate();
      if (inserted > 0){
        response.sendRedirect(ctx + "/postView.jsp?postId=" + newId);
        return;
      } else {
        out.println("<script>alert('등록 실패'); history.back();</script>");
        return;
      }
    }

  } catch(Exception e){
    e.printStackTrace();
    out.println("<script>alert('저장 중 오류가 발생했습니다.'); history.back();</script>");
    return;
  } finally {
    try { if (r!=null) r.close(); } catch(Exception ig){}
    try { if (p!=null) p.close(); } catch(Exception ig){}
    try { if (c!=null) c.close(); } catch(Exception ig){}
  }
}
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title><%= "edit".equalsIgnoreCase(mode)?"글 수정":"글 쓰기" %> - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
  :root{ --brand-700:#2e7d32; --brand-500:#43A047; --bg:#f6f8fb; --ink-900:#1f2937; --ink-700:#475569; --radius:16px; --shadow:0 12px 28px rgba(0,0,0,.06); }
  body{ background:var(--bg); color:var(--ink-900); font-family:'Noto Sans KR',system-ui,Segoe UI,Roboto,sans-serif; }
  .navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
  .navbar-brand{ font-weight:800; letter-spacing:.2px; }

  /* ▶ NAV 프로필(동그라미) */
  .nav-profile{ display:flex; align-items:center; gap:.6rem; color:#fff; text-decoration:none; }
  .nav-profile:hover{ color:#fff; opacity:.9; text-decoration:none; }
  .avatar-sm{
    width:28px; height:28px; border-radius:999px;
    display:inline-flex; align-items:center; justify-content:center;
    font-weight:900; font-size:.9rem; color:#fff;
    background:linear-gradient(135deg,#34d399,#10b981);
    box-shadow:inset 0 0 0 2px rgba(255,255,255,.15);
  }

  .card{ border:0; border-radius:var(--radius); box-shadow:var(--shadow); }
  .form-label{ font-weight:700; color:var(--ink-700); }
  .form-control:focus, .form-select:focus{ border-color:var(--brand-500); box-shadow:0 0 0 4px rgba(67,160,71,.12); }
</style>
</head>
<body>

<!-- NAV -->
<nav class="navbar navbar-expand-lg navbar-dark">
  <div class="container">
    <a class="navbar-brand" href="<%=ctx%>/index.jsp"><i class="bi bi-capsule me-1"></i>VITALINK</a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#topNav"><span class="navbar-toggler-icon"></span></button>
    <div class="collapse navbar-collapse" id="topNav">
      <ul class="navbar-nav me-auto mb-2 mb-lg-0">
        <li class="nav-item"><a class="nav-link <%= "NOTICE".equalsIgnoreCase(type)?"active":"" %>" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지사항</a></li>
        <li class="nav-item"><a class="nav-link <%= "FREE".equalsIgnoreCase(type)?"active":"" %>"   href="<%=ctx%>/boardList.jsp?type=FREE">자유게시판</a></li>
        <li class="nav-item"><a class="nav-link <%= "REVIEW".equalsIgnoreCase(type)?"active":"" %>" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기게시판</a></li>
      </ul>
      <div class="d-flex align-items-center">
        <%
          String meParam;
          try { meParam = URLEncoder.encode(sessionUser, "UTF-8"); } catch(Exception e){ meParam = sessionUser; }
        %>
        <!-- ▶ 동그란 프로필 + 닉네임 (관리자는 '관') -->
        <a class="nav-profile me-2" href="<%=ctx%>/profile.jsp?userId=<%=meParam%>">
          <span class="avatar-sm" aria-hidden="true"><%= esc(badgeChar) %></span>
          <span class="fw-semibold d-none d-md-inline"><%= esc(displayName) %></span>
        </a>
        <a class="btn btn-sm btn-light" href="<%=ctx%>/auth/logout.jsp?redirect=<%= URLEncoder.encode(currentUrl,"UTF-8") %>">로그아웃</a>
      </div>
    </div>
  </div>
</nav>

<!-- WRITE/EDIT FORM -->
<div class="container py-4">
  <div class="card p-4 p-md-5">
    <h3 class="fw-bold mb-4"><%= "edit".equalsIgnoreCase(mode)?"글 수정":"글 쓰기" %></h3>

    <form method="post" action="<%=ctx%>/write.jsp" onsubmit="return validateForm();">
      <input type="hidden" name="mode" value="<%= esc(mode) %>">
      <% if ("edit".equalsIgnoreCase(mode)) { %>
        <input type="hidden" name="postId" value="<%= postId %>">
      <% } %>

      <!-- 게시판 선택(공지 = 관리자만) -->
      <div class="mb-3">
        <label class="form-label">게시판</label>
        <select class="form-select" name="type" required>
          <% if (isAdmin) { %>
            <option value="NOTICE" <%= "NOTICE".equalsIgnoreCase(type)?"selected":"" %>>공지사항</option>
          <% } %>
          <option value="FREE"   <%= "FREE".equalsIgnoreCase(type)?"selected":"" %>>자유게시판</option>
          <option value="REVIEW" <%= "REVIEW".equalsIgnoreCase(type)?"selected":"" %>>후기게시판</option>
        </select>
      </div>

      <!-- 제목 -->
      <div class="mb-3">
        <label class="form-label">제목</label>
        <input type="text" class="form-control" name="title" maxlength="200" required value="<%= esc(title) %>" placeholder="제목을 입력하세요">
      </div>

      <!-- 내용 -->
      <div class="mb-4">
        <label class="form-label">내용</label>
        <textarea class="form-control" name="content" rows="12" required placeholder="내용을 입력하세요"><%= esc(content) %></textarea>
      </div>

      <div class="d-flex gap-2">
        <button type="submit" class="btn btn-success"><i class="bi bi-check-lg me-1"></i>저장</button>
        <a href="<%= ctx + "/boardList.jsp?type=" + esc(type==null?"FREE":type) %>" class="btn btn-outline-secondary"><i class="bi bi-x-circle me-1"></i>취소</a>
      </div>
    </form>
  </div>
</div>

<footer class="py-4 text-center"><small>ⓒ 2025 영양제 커뮤니티</small></footer>

<script>
function validateForm(){
  const title = document.querySelector('input[name="title"]').value.trim();
  const content = document.querySelector('textarea[name="content"]').value.trim();
  if (!title){ alert('제목을 입력하세요.'); return false; }
  if (!content){ alert('내용을 입력하세요.'); return false; }
  return true;
}
</script>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
