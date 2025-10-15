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
private String escPre(String s){
  if (s == null) return "";
  return esc(s).replace("\r\n","\n").replace("\r","\n").replace("\n","<br>");
}
private String initial(String s){
  if (s == null || s.trim().isEmpty()) return "?";
  return s.trim().substring(0,1).toUpperCase();
}
private String enc(String s){
  try{ return java.net.URLEncoder.encode(s==null?"":s, "UTF-8"); }catch(Exception e){ return s==null?"":s; }
}
%>

<%
request.setCharacterEncoding("UTF-8");

final String DEL_MSG = "[삭제된 댓글입니다.]";

String ctx = request.getContextPath();
String action = request.getParameter("action");

String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin = "ADMIN".equalsIgnoreCase(sessionRole) || "admin".equalsIgnoreCase(String.valueOf(sessionUser));

// 현재 페이지 리다이렉트용
String redirect = request.getRequestURI() + (request.getQueryString()==null?"":"?"+request.getQueryString());

// === CSRF 토큰 생성(없으면 발급) ===
String csrfToken = (String)session.getAttribute("csrf");
if (csrfToken == null) {
  csrfToken = java.util.UUID.randomUUID().toString();
  session.setAttribute("csrf", csrfToken);
}

/* ===================== AJAX HANDLERS ===================== */

/* 좋아요 1회만 (중복 방지) */
if ("likeOnce".equals(action)) {
  response.setCharacterEncoding("UTF-8");
  response.setContentType("application/json; charset=UTF-8");
  response.setHeader("Cache-Control", "no-store");

  if (!"POST".equalsIgnoreCase(request.getMethod())) { out.print("{\"ok\":false,\"msg\":\"허용되지 않은 요청 방식\"}"); return; }
  String h = request.getHeader("X-CSRF-Token");
  if (h == null || !h.equals(csrfToken)) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청입니다(CSRF).\"}"); return; }

  int pid = 0;
  try { pid = Integer.parseInt(request.getParameter("postId")); } catch (Exception ignore) {}
  if (sessionUser == null || pid <= 0) { out.print("{\"ok\":false,\"msg\":\"로그인이 필요합니다.\"}"); return; }

  try (Connection c = DBconnect.getConnection()) {
    boolean duplicated = false;

    try (PreparedStatement p = c.prepareStatement("INSERT INTO POST_LIKE (POST_ID, USER_ID) VALUES (?,?)")) {
      p.setInt(1, pid);
      p.setString(2, sessionUser);
      p.executeUpdate();
    } catch (java.sql.SQLIntegrityConstraintViolationException dup) {
      duplicated = true; // 유니크 제약 위반
    } catch (java.sql.SQLException ex) {
      String state = ex.getSQLState();
      int code = ex.getErrorCode();
      if ("23000".equals(state) || code == 1) { // 다양한 DB의 유니크 위반 케이스
        duplicated = true;
      } else {
        throw ex;
      }
    }

    int cnt = 0;
    try (PreparedStatement p = c.prepareStatement("SELECT COUNT(*) FROM POST_LIKE WHERE POST_ID=?")) {
      p.setInt(1, pid);
      try (ResultSet r = p.executeQuery()) { if (r.next()) cnt = r.getInt(1); }
    }

    if (duplicated) {
      out.print("{\"ok\":false,\"already\":true,\"msg\":\"이미 좋아요를 누르셨습니다.\",\"count\":"+cnt+"}");
    } else {
      out.print("{\"ok\":true,\"count\":"+cnt+"}");
    }
  } catch (Exception e) {
    e.printStackTrace();
    out.print("{\"ok\":false,\"msg\":\"처리 중 서버 오류\"}");
  }
  return;
}

/* 댓글 목록 */
if ("loadComments".equals(action)) {
  response.setCharacterEncoding("UTF-8");
  response.setContentType("application/json; charset=UTF-8");
  response.setHeader("Cache-Control", "no-store");

  // 목록은 GET/POST 모두 허용(헤더에 토큰이 있으면 검사)
  String hOpt = request.getHeader("X-CSRF-Token");
  if (hOpt != null && !hOpt.equals(csrfToken)) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청입니다(CSRF).\"}"); return; }

  int pid = 0;
  try { pid = Integer.parseInt(request.getParameter("postId")); } catch (Exception ignore) {}
  if (pid <= 0) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청\"}"); return; }

  StringBuilder items = new StringBuilder(); int total = 0;
  try (Connection c = DBconnect.getConnection()) {
    try (PreparedStatement p = c.prepareStatement("SELECT COUNT(*) FROM POST_COMMENT WHERE POST_ID=?")) {
      p.setInt(1, pid);
      try (ResultSet r = p.executeQuery()) { if (r.next()) total = r.getInt(1); }
    }
    try (PreparedStatement p = c.prepareStatement(
      "SELECT COMMENT_ID, USER_ID, CONTENT, " +
      "       TO_CHAR(CREATED_AT,'YYYY-MM-DD HH24:MI') AS CD, " +
      "       TO_CHAR(NVL(UPDATED_AT, CREATED_AT),'YYYY-MM-DD HH24:MI') AS UD " +
      "  FROM POST_COMMENT WHERE POST_ID=? ORDER BY COMMENT_ID ASC")) {
      p.setInt(1, pid);
      try (ResultSet r = p.executeQuery()) {
        items.append("["); boolean first = true;
        while (r.next()) {
          if (!first) items.append(","); first = false;
          int cid = r.getInt("COMMENT_ID");
          String uid = r.getString("USER_ID");
          String cont = r.getString("CONTENT");
          String cd = r.getString("CD");
          String ud = r.getString("UD");

          String displayUser = "ANON".equalsIgnoreCase(uid) ? "탈퇴한 사용자" : uid;
          String safeCont = esc(cont).replace("\n","\\n");

          items.append("{\"id\":").append(cid)
               .append(",\"user\":\"").append(esc(displayUser)).append("\"")
               .append(",\"content\":\"").append(safeCont).append("\"")
               .append(",\"created\":\"").append(cd).append("\"")
               .append(",\"updated\":\"").append(ud).append("\"")
               .append("}");
        }
        items.append("]");
      }
    }
    out.print("{\"ok\":true,\"total\":" + total + ",\"items\":" + items.toString() + "}");
  } catch (Exception e) {
    e.printStackTrace();
    out.print("{\"ok\":false,\"msg\":\"불러오기 오류\"}");
  }
  return;
}

/* 댓글 등록 */
if ("addComment".equals(action)) {
  response.setCharacterEncoding("UTF-8");
  response.setContentType("application/json; charset=UTF-8");
  response.setHeader("Cache-Control", "no-store");

  if (!"POST".equalsIgnoreCase(request.getMethod())) { out.print("{\"ok\":false,\"msg\":\"허용되지 않은 요청 방식\"}"); return; }
  String h = request.getHeader("X-CSRF-Token");
  if (h == null || !h.equals(csrfToken)) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청입니다(CSRF).\"}"); return; }

  if (sessionUser == null) { out.print("{\"ok\":false,\"msg\":\"로그인이 필요합니다.\"}"); return; }

  int pid = 0;
  String content = request.getParameter("content");
  try { pid = Integer.parseInt(request.getParameter("postId")); } catch (Exception ignore) {}

  if (pid <= 0 || content == null || content.isBlank()) { out.print("{\"ok\":false,\"msg\":\"내용을 입력하세요.\"}"); return; }
  if (content.length() > 2000) { out.print("{\"ok\":false,\"msg\":\"댓글은 최대 2000자입니다.\"}"); return; }

  try (Connection c = DBconnect.getConnection()) {
    try (PreparedStatement p = c.prepareStatement(
      "INSERT INTO POST_COMMENT (POST_ID, USER_ID, CONTENT, CREATED_AT) VALUES (?,?,?,SYSDATE)")) {
      p.setInt(1, pid);
      p.setString(2, sessionUser);
      p.setString(3, content);
      p.executeUpdate();
    }
    out.print("{\"ok\":true}");
  } catch (Exception e) {
    e.printStackTrace();
    out.print("{\"ok\":false,\"msg\":\"등록 중 서버 오류\"}");
  }
  return;
}

/* 댓글 수정 (작성자만) */
if ("updateComment".equals(action)) {
  response.setCharacterEncoding("UTF-8");
  response.setContentType("application/json; charset=UTF-8");
  response.setHeader("Cache-Control", "no-store");

  if (!"POST".equalsIgnoreCase(request.getMethod())) { out.print("{\"ok\":false,\"msg\":\"허용되지 않은 요청 방식\"}"); return; }
  String h = request.getHeader("X-CSRF-Token");
  if (h == null || !h.equals(csrfToken)) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청입니다(CSRF).\"}"); return; }

  if (sessionUser == null) { out.print("{\"ok\":false,\"msg\":\"로그인이 필요합니다.\"}"); return; }

  int cid = 0;
  try { cid = Integer.parseInt(request.getParameter("commentId")); } catch (Exception ignore) {}
  String content = request.getParameter("content");

  if (cid <= 0 || content == null || content.isBlank()) { out.print("{\"ok\":false,\"msg\":\"내용을 입력하세요.\"}"); return; }
  if (content.length() > 2000) { out.print("{\"ok\":false,\"msg\":\"댓글은 최대 2000자입니다.\"}"); return; }

  try (Connection c = DBconnect.getConnection()) {
    String owner = null;
    String curContent = null;
    try (PreparedStatement p = c.prepareStatement("SELECT USER_ID, CONTENT FROM POST_COMMENT WHERE COMMENT_ID=?")) {
      p.setInt(1, cid);
      try (ResultSet r = p.executeQuery()) { if (r.next()) { owner = r.getString(1); curContent = r.getString(2);} }
    }
    if (owner == null) { out.print("{\"ok\":false,\"msg\":\"존재하지 않는 댓글입니다.\"}"); return; }
    if (DEL_MSG.equals(curContent)) { out.print("{\"ok\":false,\"msg\":\"삭제된 댓글은 수정할 수 없습니다.\"}"); return; }
    if (!sessionUser.equals(owner)) { out.print("{\"ok\":false,\"msg\":\"본인 댓글만 수정할 수 있습니다.\"}"); return; }

    try (PreparedStatement p = c.prepareStatement(
        "UPDATE POST_COMMENT SET CONTENT=?, UPDATED_AT=SYSDATE WHERE COMMENT_ID=? AND USER_ID=?")) {
      p.setString(1, content);
      p.setInt(2, cid);
      p.setString(3, sessionUser);
      int rows = p.executeUpdate();
      out.print(rows > 0 ? "{\"ok\":true}" : "{\"ok\":false,\"msg\":\"수정 실패\"}");
    }
  } catch (Exception e) {
    e.printStackTrace();
    out.print("{\"ok\":false,\"msg\":\"수정 중 서버 오류\"}");
  }
  return;
}

/* 댓글 삭제 (작성자 또는 관리자) — 소프트삭제 */
if ("deleteComment".equals(action)) {
  response.setCharacterEncoding("UTF-8");
  response.setContentType("application/json; charset=UTF-8");
  response.setHeader("Cache-Control", "no-store");

  if (!"POST".equalsIgnoreCase(request.getMethod())) { out.print("{\"ok\":false,\"msg\":\"허용되지 않은 요청 방식\"}"); return; }
  String h = request.getHeader("X-CSRF-Token");
  if (h == null || !h.equals(csrfToken)) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청입니다(CSRF).\"}"); return; }

  if (sessionUser == null) { out.print("{\"ok\":false,\"msg\":\"로그인이 필요합니다.\"}"); return; }

  int cid = 0;
  try { cid = Integer.parseInt(request.getParameter("commentId")); } catch (Exception ignore) {}
  if (cid <= 0) { out.print("{\"ok\":false,\"msg\":\"잘못된 요청\"}"); return; }

  try (Connection c = DBconnect.getConnection()) {
    String owner = null;
    String curContent = null;
    try (PreparedStatement p = c.prepareStatement("SELECT USER_ID, CONTENT FROM POST_COMMENT WHERE COMMENT_ID=?")) {
      p.setInt(1, cid);
      try (ResultSet r = p.executeQuery()) { if (r.next()) { owner = r.getString(1); curContent = r.getString(2); } }
    }
    if (owner == null) { out.print("{\"ok\":false,\"msg\":\"이미 삭제되었거나 없는 댓글\"}"); return; }
    if (!(sessionUser.equals(owner) || isAdmin)) { out.print("{\"ok\":false,\"msg\":\"삭제 권한이 없습니다.\"}"); return; }
    if (DEL_MSG.equals(curContent)) { out.print("{\"ok\":false,\"msg\":\"이미 삭제된 댓글입니다.\"}"); return; }

    try (PreparedStatement p = c.prepareStatement(
      "UPDATE POST_COMMENT SET CONTENT=?, UPDATED_AT=SYSDATE WHERE COMMENT_ID=?")) {
      p.setString(1, DEL_MSG);
      p.setInt(2, cid);
      int u = p.executeUpdate();
      out.print(u > 0 ? "{\"ok\":true,\"soft\":true}" : "{\"ok\":false,\"msg\":\"삭제 실패\"}");
    }
  } catch (Exception e) {
    e.printStackTrace();
    out.print("{\"ok\":false,\"msg\":\"삭제 중 서버 오류\"}");
  }
  return;
}
/* =================== /AJAX HANDLERS =================== */

/* =============== 본문 조회/표시 준비 =============== */
int postId = 0;
try { postId = Integer.parseInt(request.getParameter("postId")); } catch (Exception ignore) {}
if (postId <= 0) {
  out.println("<script>alert('잘못된 접근입니다.'); location.href='"+ctx+"/index.jsp';</script>");
  return;
}

String boardType = null, title = null, writer = null, content = null, dt = null;
int views = 0, likeCount = 0;
boolean likedByMe = false;

Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

try {
  conn = DBconnect.getConnection();

  // 조회수 증가(단순)
  try (PreparedStatement up = conn.prepareStatement("UPDATE BOARD SET VIEWS = NVL(VIEWS,0) + 1 WHERE POST_ID=?")) {
    up.setInt(1, postId);
    up.executeUpdate();
  }

  // 게시글 조회
  String sql = "SELECT POST_ID, BOARD_TYPE, TITLE, WRITER, CONTENT, " +
               "       TO_CHAR(POST_DATE,'YYYY-MM-DD HH24:MI') AS DT, " +
               "       NVL(VIEWS,0) AS VIEWS " +
               "  FROM BOARD WHERE POST_ID=?";
  ps = conn.prepareStatement(sql);
  ps.setInt(1, postId);
  rs = ps.executeQuery();
  if (rs.next()) {
    boardType = rs.getString("BOARD_TYPE");
    title     = rs.getString("TITLE");
    writer    = rs.getString("WRITER");
    content   = rs.getString("CONTENT");
    dt        = rs.getString("DT");
    views     = rs.getInt("VIEWS");
  } else {
    out.println("<script>alert('게시글을 찾을 수 없습니다.'); location.href='"+ctx+"/index.jsp';</script>");
    return;
  }
  rs.close(); ps.close();

  // 좋아요 수 & 내가 눌렀는지
  try (PreparedStatement p = conn.prepareStatement("SELECT COUNT(*) FROM POST_LIKE WHERE POST_ID=?")) {
    p.setInt(1, postId);
    try (ResultSet r = p.executeQuery()) { if (r.next()) likeCount = r.getInt(1); }
  }
  if (sessionUser != null) {
    try (PreparedStatement p = conn.prepareStatement("SELECT 1 FROM POST_LIKE WHERE POST_ID=? AND USER_ID=?")) {
      p.setInt(1, postId); p.setString(2, sessionUser);
      try (ResultSet r = p.executeQuery()) { likedByMe = r.next(); }
    }
  }

} catch (Exception e) {
  e.printStackTrace();
  out.println("<script>alert('게시글 조회 중 오류가 발생했습니다.'); history.back();</script>");
  return;
} finally {
  try { if (rs != null) rs.close(); } catch (Exception ignore){}
  try { if (ps != null) ps.close(); } catch (Exception ignore){}
  try { if (conn != null) conn.close(); } catch (Exception ignore){}
}

// 표시용: 탈퇴 계정 닉네임
String displayWriter = "ANON".equalsIgnoreCase(String.valueOf(writer)) ? "탈퇴한 사용자" : writer;

// 네비 아바타 글자
String displayName = (sessionName!=null && !sessionName.isBlank()) ? sessionName : sessionUser;
String avatarLetter = (isAdmin ? "관" : initial(displayName));

// 권한: 수정은 작성자만, 삭제는 작성자 또는 관리자
boolean canEdit   = (sessionUser != null) && sessionUser.equals(writer);
boolean canDelete = (sessionUser != null) && (sessionUser.equals(writer) || isAdmin);
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title><%= esc(title) %> - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="csrf-token" content="<%= esc(csrfToken) %>">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
  :root{
    --brand-700:#2e7d32; --brand-500:#43A047;
    --bg:#f6f8fb; --ink-900:#1f2937; --ink-600:#475569;
    --radius:16px; --shadow:0 12px 28px rgba(0,0,0,.06);
  }
  body{ background:var(--bg); color:var(--ink-900); font-family:'Noto Sans KR',system-ui,Segoe UI,Roboto,sans-serif; }
  .navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
  .navbar-brand{ font-weight:800; letter-spacing:.2px; }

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

  .post-card{ border:0; border-radius:var(--radius); box-shadow:var(--shadow); }
  .post-title{ font-weight:800; }
  .post-meta{ color:var(--ink-600); font-size:.95rem; }
  .post-content{ white-space:pre-wrap; line-height:1.8; font-size:1.025rem; }
  .meta-dot::before{ content:"·"; margin:0 .5rem; opacity:.5; }

  .comment-card { border:1px solid #e9ecef; border-radius:14px; padding:14px; background:#fff; }
  .avatar { width:36px; height:36px; border-radius:50%; display:inline-flex; align-items:center; justify-content:center; font-weight:700; }
  .avatar.bg-1 { background:#e3f2fd; color:#1976d2; }
  .avatar.bg-2 { background:#e8f5e9; color:#2e7d32; }
  .avatar.bg-3 { background:#fff3e0; color:#ef6c00; }
  .avatar.bg-4 { background:#f3e5f5; color:#6a1b9a; }
  .cmt-actions .btn { --bs-btn-padding-y:.2rem; --bs-btn-padding-x:.5rem; }
  .cmt-content { white-space:pre-wrap; }
  .like-indicator i { vertical-align:-2px; }
  .badge-deleted { background:#f8fafc; border:1px solid #e2e8f0; color:#64748b; }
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
        <li class="nav-item"><a class="nav-link <%= "NOTICE".equalsIgnoreCase(boardType)?"active":"" %>" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지사항</a></li>
        <li class="nav-item"><a class="nav-link <%= "FREE".equalsIgnoreCase(boardType)?"active":"" %>"   href="<%=ctx%>/boardList.jsp?type=FREE">자유게시판</a></li>
        <li class="nav-item"><a class="nav-link <%= "REVIEW".equalsIgnoreCase(boardType)?"active":"" %>" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기게시판</a></li>
      </ul>
      <div class="d-flex align-items-center">
        <%
          if (sessionUser == null) {
        %>
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%= enc(redirect) %>" class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp" class="btn btn-sm btn-outline-light">회원가입</a>
        <%
          } else {
        %>
          <a class="nav-avatar me-2" href="<%=ctx%>/settings.jsp" title="내 계정"><%= esc(avatarLetter) %></a>
          <a class="nav-name text-decoration-none" href="<%=ctx%>/settings.jsp"><%= esc((sessionName!=null && !sessionName.isBlank())?sessionName:sessionUser) %></a>
          <a href="<%=ctx%>/auth/logout.jsp?redirect=<%= enc(redirect) %>" class="btn btn-sm btn-light ms-2">로그아웃</a>
        <%
          }
        %>
      </div>
    </div>
  </div>
</nav>

<!-- POST -->
<div class="container py-4">
  <div class="card post-card p-3 p-md-4">
    <div class="d-flex align-items-center justify-content-between">
      <h3 class="post-title mb-2"><%= esc(title) %></h3>
      <span class="ms-2 like-indicator" style="user-select:none;">
        <i id="likeIcon" class="bi bi-heart<%= likedByMe ? "-fill text-danger" : "" %> fs-5"></i>
        <span id="likeCnt" class="ms-1"><%= likeCount %></span>
      </span>
    </div>

    <div class="post-meta mb-3">
      <span><i class="bi bi-person"></i> <%= esc(displayWriter) %></span>
      <span class="meta-dot"></span>
      <span><i class="bi bi-clock"></i> <%= dt %></span>
      <span class="meta-dot"></span>
      <span><i class="bi bi-eye"></i> <%= views %></span>
    </div>

    <div class="post-content mb-4"><%= escPre(content) %></div>

    <!-- 액션 라인 -->
    <div class="d-flex gap-2 mb-3 align-items-center">
      <a href="<%= ctx + "/boardList.jsp?type=" + enc(boardType==null? "": boardType) %>" class="btn btn-outline-success btn-sm">
        <i class="bi bi-list-ul me-1"></i>목록
      </a>

      <% if (canEdit) { %>
        <a href="<%= ctx + "/write.jsp?mode=edit&postId=" + postId + "&type=" + enc(boardType==null? "": boardType) %>"
           class="btn btn-warning btn-sm">
          <i class="bi bi-pencil-square me-1"></i>수정
        </a>
      <% } %>

      <% if (canDelete) { %>
        <a href="<%= ctx + "/postDelete.jsp?postId=" + postId + "&type=" + enc(boardType==null? "": boardType) %>"
           class="btn btn-danger btn-sm" onclick="return confirm('정말 삭제하시겠습니까?');">
          <i class="bi bi-trash3 me-1"></i>삭제
        </a>
      <% } %>

      <button class="btn btn-outline-secondary btn-sm ms-auto" id="btnCopy">
        <i class="bi bi-link-45deg me-1"></i>링크복사
      </button>
      <button id="btnLikeOnce" class="btn btn-outline-primary btn-sm" <%= (sessionUser==null) ? "disabled" : "" %>>
        <i class="bi bi-heart me-1"></i> 좋아요
      </button>
    </div>

    <!-- 댓글 -->
    <div class="border-top pt-3">
      <div class="d-flex align-items-center justify-content-between mb-2">
        <h5 class="mb-0">댓글 <span class="text-muted" id="cmtTotal">(0)</span></h5>
      </div>

      <!-- 댓글 작성 -->
      <div class="mb-3">
        <textarea id="cmtContent" class="form-control" rows="3"
          placeholder="<%= (sessionUser==null) ? "로그인 후 댓글을 작성할 수 있습니다." : "댓글을 입력하세요 (최대 2000자)" %>"
          <%= (sessionUser==null) ? "disabled" : "" %>></textarea>
        <div class="d-flex justify-content-end mt-2">
          <button id="btnCmtAdd" class="btn btn-success" <%= (sessionUser==null) ? "disabled" : "" %>>
            <i class="bi bi-chat-dots me-1"></i>등록
          </button>
        </div>
      </div>

      <!-- 댓글 목록 -->
      <div id="cmtList" class="vstack gap-3"></div>
    </div>
  </div>
</div>

<footer class="py-4 text-center">
  <small>ⓒ 2025 영양제 커뮤니티</small>
</footer>

<script>
// === CSRF 토큰 ===
const CSRF = document.querySelector('meta[name="csrf-token"]').content;

// 공통 fetch 유틸 (text → JSON) + CSRF 헤더 자동 첨부
async function fetchJSON(url, opts){
  opts = opts || {};
  opts.headers = Object.assign({'X-CSRF-Token': CSRF}, opts.headers || {});
  const res = await fetch(url, Object.assign({ cache:'no-store' }, opts));
  const text = await res.text();
  try { return { ok: res.ok, data: JSON.parse(text) }; }
  catch(e){ console.error('Non-JSON response:', text); throw new Error('서버 오류'); }
}

const ctx = "<%=ctx%>";
const postId = <%=postId%>;
const isLoggedIn = <%= (sessionUser != null) ? "true" : "false" %>;
const me = "<%= esc(sessionUser) %>";
const isAdmin = <%= isAdmin ? "true" : "false" %>;
const DEL_MSG = "<%= DEL_MSG %>";

// 서버 상태로 초기화된 좋아요 플래그
let liked = <%= likedByMe ? "true" : "false" %>;

/* 좋아요(하트) 버튼: 요청 중에만 잠깐 비활성화, 이후엔 클릭 가능 */
(function(){
  const btn  = document.getElementById('btnLikeOnce');
  const cntEl = document.getElementById('likeCnt');
  const icon  = document.getElementById('likeIcon');
  if (!btn) return;

  btn.addEventListener('click', async function(){
    if (!isLoggedIn) { alert('로그인 후 이용 가능합니다.'); return; }

    // 이미 눌렀다면 서버 호출 없이 즉시 안내만
    if (liked) { alert('이미 좋아요를 누르셨습니다.'); return; }

    btn.disabled = true; // 요청중 잠깐만 비활성화
    try{
      const body = new URLSearchParams();
      body.append('action','likeOnce');
      body.append('postId', String(postId));

      const {data} = await fetchJSON(ctx + "/postView.jsp", {
        method:'POST',
        headers:{ 'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8' },
        body: body.toString()
      });

      // 서버 카운트 반영
      if (typeof data.count === 'number' && cntEl) cntEl.textContent = data.count;

      if (data.ok || data.already){
        liked = true; // 이후엔 호출 안 함
        if (icon) icon.className = 'bi bi-heart-fill text-danger fs-5';
        if (data.already) alert(data.msg || '이미 좋아요를 누르셨습니다.');
      } else {
        alert(data.msg || '처리 중 오류가 발생했습니다.');
      }
    }catch(err){
      alert(err.message || '네트워크/서버 오류');
    }finally{
      btn.disabled = false; // 항상 다시 활성화
    }
  });
})();

/* ✨ 같은 사용자면 항상 같은 색: 사용자명 해시 → 1..4 */
function colorIdxFor(user) {
  if (!user) return 1;
  let h = 0;
  for (let i = 0; i < user.length; i++) {
    h = (h * 31 + user.charCodeAt(i)) >>> 0; // unsigned 32-bit
  }
  return (h % 4) + 1; // .bg-1 ~ .bg-4
}

/* 댓글 렌더 */
function renderComments(items,total){
  document.getElementById('cmtTotal').textContent = '(' + total + ')';
  const box = document.getElementById('cmtList');
  box.innerHTML = '';
  if (!items || items.length===0){
    box.innerHTML = '<div class="text-muted small">등록된 댓글이 없습니다.</div>';
    return;
  }
  items.forEach(function(it){
    const isDeleted = (it.content === DEL_MSG);
    const canEdit = !isDeleted && isLoggedIn && (it.user===me);
    const canDel  = isLoggedIn && (isAdmin || it.user===me);
    const colorIdx = colorIdxFor(it.user);
    const isEdited = (it.updated && it.updated !== it.created);

    const el = document.createElement('div');
    el.className = 'comment-card';
    el.setAttribute('data-id', it.id);

    const editedBadge = (!isDeleted && isEdited) ? '<span class="badge rounded-pill text-bg-light border ms-2">수정됨</span>' : '';
    const deletedBadge = isDeleted ? '<span class="badge badge-deleted ms-2">삭제됨</span>' : '';

    el.innerHTML =
      '<div class="d-flex gap-3">' +
        '<div class="avatar bg-'+colorIdx+'">'+ (it.user ? it.user.charAt(0).toUpperCase() : '?') +'</div>' +
        '<div class="flex-grow-1">' +
          '<div class="d-flex justify-content-between align-items-center">' +
            '<div class="fw-semibold">'+ it.user + editedBadge + deletedBadge +'</div>' +
            '<div class="text-muted small">'+ it.created +'</div>' +
          '</div>' +
          '<div class="cmt-content mt-1">'+ it.content +'</div>' +
          '<div class="cmt-actions mt-2 text-end" '+ (isDeleted?'style="display:none"':'') +'>' +
            (canEdit ? '<button class="btn btn-outline-secondary btn-sm me-1" data-act="edit"><i class="bi bi-pencil-square me-1"></i>수정</button>' : '') +
            (canDel  ? '<button class="btn btn-outline-danger btn-sm" data-act="del"><i class="bi bi-trash me-1"></i>삭제</button>' : '') +
          '</div>' +
        '</div>' +
      '</div>';

    // 이벤트: 수정/삭제
    const editBtn = el.querySelector('button[data-act="edit"]');
    const delBtn  = el.querySelector('button[data-act="del"]');

    if (editBtn){
      editBtn.addEventListener('click', function(){
        const contentEl = el.querySelector('.cmt-content');
        const actionsEl = el.querySelector('.cmt-actions');
        const origText = contentEl.innerText;

        const editBox = document.createElement('div');
        editBox.className = 'mt-2';
        editBox.innerHTML =
          '<textarea class="form-control" rows="3">'+ origText.replace(/</g,'&lt;').replace(/>/g,'&gt;') +'</textarea>' +
          '<div class="text-end mt-2">' +
            '<button class="btn btn-primary btn-sm me-1" data-act="save"><i class="bi bi-check2 me-1"></i>저장</button>' +
            '<button class="btn btn-outline-secondary btn-sm" data-act="cancel"><i class="bi bi-x-lg me-1"></i>취소</button>' +
          '</div>';

        contentEl.style.display = 'none';
        actionsEl.style.display = 'none';
        contentEl.after(editBox);

        const saveBtn = editBox.querySelector('button[data-act="save"]');
        const cancelBtn = editBox.querySelector('button[data-act="cancel"]');
        const textarea = editBox.querySelector('textarea');

        saveBtn.addEventListener('click', async function(){
          const newVal = (textarea.value || '').trim();
          if (!newVal){ alert('내용을 입력하세요.'); return; }
          if (newVal.length > 2000){ alert('댓글은 최대 2000자입니다.'); return; }
          try{
            const body = new URLSearchParams();
            body.append('action','updateComment');
            body.append('commentId', el.getAttribute('data-id'));
            body.append('content', newVal);
            const {data} = await fetchJSON(ctx + "/postView.jsp", {
              method:'POST',
              headers:{ 'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8' },
              body: body.toString()
            });
            if (data.ok){ loadComments(); }
            else alert(data.msg || '수정 실패');
          }catch(err){ alert(err.message || '서버 오류'); }
        });

        cancelBtn.addEventListener('click', function(){
          editBox.remove();
          contentEl.style.display = '';
          actionsEl.style.display = '';
        });
      });
    }

    if (delBtn){
      delBtn.addEventListener('click', async function(){
        if (!confirm('댓글을 삭제하시겠어요? 삭제 후에는 복구할 수 없습니다.')) return;
        const cid = el.getAttribute('data-id');
        try{
          const body = new URLSearchParams();
          body.append('action','deleteComment');
          body.append('commentId', cid);
          const {data} = await fetchJSON(ctx + "/postView.jsp", {
            method:'POST',
            headers:{ 'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8' },
            body: body.toString()
          });
          if (data.ok) loadComments();
          else alert(data.msg || '삭제 실패');
        }catch(err){ alert(err.message || '서버 오류'); }
      });
    }

    box.appendChild(el);
  });
}

/* 댓글 목록 불러오기 */
async function loadComments(){
  try{
    const {data} = await fetchJSON(ctx + "/postView.jsp?action=loadComments&postId=" + postId);
    if (data.ok) renderComments(data.items, data.total);
    else alert(data.msg || '불러오기 실패');
  }catch(err){ alert(err.message || '네트워크/서버 오류'); }
}

/* 댓글 등록 (POST + CSRF) */
(function(){
  const addBtn = document.getElementById('btnCmtAdd');
  if (!addBtn) return;
  let isPosting = false;

  addBtn.addEventListener('click', async function(){
    if (!isLoggedIn) { alert('로그인 후 이용 가능합니다.'); return; }
    if (isPosting) return;

    const t = document.getElementById('cmtContent');
    const val = (t.value||'').trim();
    if (!val){ alert('내용을 입력하세요.'); return; }
    if (val.length>2000){ alert('댓글은 최대 2000자입니다.'); return; }

    try{
      isPosting = true; addBtn.disabled = true;
      const body = new URLSearchParams();
      body.append('action','addComment');
      body.append('postId', String(postId));
      body.append('content', val);

      const {data} = await fetchJSON(ctx + "/postView.jsp", {
        method:'POST',
        headers: { 'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8' },
        body: body.toString()
      });

      if (data.ok){ t.value=''; loadComments(); }
      else alert(data.msg || '등록 실패');
    }catch(err){
      alert(err.message || '네트워크/서버 오류');
    }finally{
      isPosting = false; addBtn.disabled = false;
    }
  });
})();

/* 링크 복사 */
(function(){
  const btnCopy = document.getElementById('btnCopy');
  if (!btnCopy) return;
  btnCopy.addEventListener('click', async function(){
    try{ await navigator.clipboard.writeText(location.href); alert('링크가 복사되었습니다.'); }catch(e){}
  });
})();

// 초기 로드
loadComments();
</script>

<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
