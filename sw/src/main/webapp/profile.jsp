<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="JDBC.DBconnect" %>
<%@ page import="java.net.URLEncoder" %>

<%! // ===== 유틸 =====
  private String esc(String s){
    if (s == null) return "";
    return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
            .replace("\"","&quot;").replace("'","&#39;");
  }
  private String initial(String s){
    if (s == null || s.trim().isEmpty()) return "?";
    return s.trim().substring(0,1).toUpperCase();
  }
%>

<%
request.setCharacterEncoding("UTF-8");

String ctx = request.getContextPath();
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");

// 프로필 대상 사용자ID (?u=)
String u = request.getParameter("u");
if (u == null || u.trim().isEmpty()) {
  if (sessionUser == null) {
    response.sendRedirect(ctx + "/auth/login.jsp?redirect=" + URLEncoder.encode(request.getRequestURI(), "UTF-8"));
    return;
  }
  u = sessionUser; // 파라미터 없으면 내 프로필
}
u = u.trim();

String name = null, role = null, regDate = null;
long cntPosts = 0, cntComments = 0, cntLikesGiven = 0, cntLikesReceived = 0;

java.util.List<java.util.Map<String,Object>> recentPosts = new java.util.ArrayList<>();

Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

try{
  conn = DBconnect.getConnection();

  // 회원 정보
  ps = conn.prepareStatement("SELECT NAME, ROLE, TO_CHAR(REG_DATE,'YYYY-MM-DD') FROM MEMBERS WHERE USER_ID=?");
  ps.setString(1, u);
  rs = ps.executeQuery();
  if (rs.next()){
    name = rs.getString(1);
    role = rs.getString(2);
    regDate = rs.getString(3);
  }
  rs.close(); ps.close();

  if (name == null){
    out.println("<script>alert('존재하지 않는 사용자입니다.'); history.back();</script>");
    return;
  }

  // 통계
  ps = conn.prepareStatement("SELECT COUNT(*) FROM BOARD WHERE WRITER=?");
  ps.setString(1, u);
  rs = ps.executeQuery(); if (rs.next()) cntPosts = rs.getLong(1); rs.close(); ps.close();

  ps = conn.prepareStatement("SELECT COUNT(*) FROM POST_COMMENT WHERE USER_ID=?");
  ps.setString(1, u);
  rs = ps.executeQuery(); if (rs.next()) cntComments = rs.getLong(1); rs.close(); ps.close();

  ps = conn.prepareStatement("SELECT COUNT(*) FROM POST_LIKE WHERE USER_ID=?"); // 내가 누른 좋아요
  ps.setString(1, u);
  rs = ps.executeQuery(); if (rs.next()) cntLikesGiven = rs.getLong(1); rs.close(); ps.close();

  ps = conn.prepareStatement(
    "SELECT COUNT(*) " +
    "  FROM POST_LIKE pl JOIN BOARD b ON pl.POST_ID=b.POST_ID " +
    " WHERE b.WRITER=?"); // 내 글이 받은 좋아요
  ps.setString(1, u);
  rs = ps.executeQuery(); if (rs.next()) cntLikesReceived = rs.getLong(1); rs.close(); ps.close();

  // 최근 작성글 5개
  ps = conn.prepareStatement(
    "SELECT POST_ID, BOARD_TYPE, TITLE, TO_CHAR(POST_DATE,'YYYY-MM-DD') DT, VIEWS, " +
    "       (SELECT COUNT(*) FROM POST_LIKE pl WHERE pl.POST_ID=b.POST_ID) LIKES, " +
    "       (SELECT COUNT(*) FROM POST_COMMENT pc WHERE pc.POST_ID=b.POST_ID) CMT " +
    "  FROM BOARD b WHERE WRITER=? ORDER BY POST_DATE DESC FETCH FIRST 5 ROWS ONLY");
  ps.setString(1, u);
  rs = ps.executeQuery();
  while (rs.next()){
    java.util.Map<String,Object> row = new java.util.HashMap<>();
    row.put("POST_ID", rs.getInt("POST_ID"));
    row.put("BOARD_TYPE", rs.getString("BOARD_TYPE"));
    row.put("TITLE", rs.getString("TITLE"));
    row.put("DT", rs.getString("DT"));
    row.put("VIEWS", rs.getInt("VIEWS"));
    row.put("LIKES", rs.getInt("LIKES"));
    row.put("CMT", rs.getInt("CMT"));
    recentPosts.add(row);
  }
  rs.close(); ps.close();

}catch(Exception e){
  e.printStackTrace();
}finally{
  try{ if (rs!=null) rs.close(); }catch(Exception ig){}
  try{ if (ps!=null) ps.close(); }catch(Exception ig){}
  try{ if (conn!=null) conn.close(); }catch(Exception ig){}
}
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title><%= esc(name) %>님의 프로필 - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;600;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
:root{ --brand-700:#2e7d32; --brand-500:#43A047; --bg:#f6f8fb; --ink:#1f2937; }
body{ background:var(--bg); font-family:'Noto Sans KR',system-ui,-apple-system,Segoe UI,Roboto,sans-serif; color:var(--ink); }
.navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
.navbar-brand{ font-weight:800; letter-spacing:.2px; }
.card{ border-radius:16px; }
.avatar{
  width:88px;height:88px;border-radius:999px;display:flex;align-items:center;justify-content:center;
  font-weight:800;font-size:1.8rem;color:#fff;background:linear-gradient(135deg,#34d399,#10b981);
}
.stat{ text-align:center; }
.stat .num{ font-weight:800; font-size:1.1rem; }
.badge-role{ background:#ecfdf5; color:#065f46; border:1px solid #a7f3d0; }
.btn-outline-brand{ border-color:#86efac; color:#166534; }
.btn-outline-brand:hover{ background:#dcfce7; }
</style>
</head>
<body>

<nav class="navbar navbar-expand-lg navbar-dark">
  <div class="container">
    <a class="navbar-brand" href="<%=ctx%>/index.jsp"><i class="bi bi-capsule me-1"></i>VITALINK</a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#nav">
      <span class="navbar-toggler-icon"></span>
    </button>
    <div class="collapse navbar-collapse" id="nav">
      <ul class="navbar-nav me-auto">
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=FREE">자유</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지</a></li>
      </ul>
      <div class="d-flex">
        <% if (sessionUser != null) { %>
          <a class="btn btn-sm btn-light" href="<%=ctx%>/settings.jsp">내 계정</a>
        <% } else { %>
          <a class="btn btn-sm btn-light me-2" href="<%=ctx%>/auth/login.jsp">로그인</a>
          <a class="btn btn-sm btn-outline-light" href="<%=ctx%>/auth/join.jsp">회원가입</a>
        <% } %>
      </div>
    </div>
  </div>
</nav>

<div class="container py-4 py-md-5">
  <!-- 헤더 -->
  <div class="card p-3 p-md-4 mb-3">
    <div class="d-flex align-items-center gap-3">
      <div class="avatar"><%= initial(name!=null && !name.isBlank()? name : u) %></div>
      <div class="flex-grow-1">
        <h3 class="fw-bold mb-1"><%= esc(name) %> <small class="text-muted fs-6">@<%= esc(u) %></small></h3>
        <div class="d-flex flex-wrap align-items-center gap-2">
          <span class="badge rounded-pill badge-role"><i class="bi bi-award me-1"></i><%= esc(role) %></span>
          <span class="text-muted small">가입: <%= esc(regDate) %></span>
        </div>
      </div>
      <div class="d-flex gap-2">
        <% if (sessionUser != null && sessionUser.equals(u)) { %>
          <a class="btn btn-outline-brand" href="<%=ctx%>/settings.jsp"><i class="bi bi-gear me-1"></i> 설정</a>
        <% } %>
      </div>
    </div>
  </div>

  <!-- 통계 -->
  <div class="row g-3 mb-4">
    <div class="col-6 col-md-3">
      <div class="card p-3 stat">
        <div class="text-muted small">작성 글</div>
        <div class="num"><%= cntPosts %></div>
      </div>
    </div>
    <div class="col-6 col-md-3">
      <div class="card p-3 stat">
        <div class="text-muted small">작성 댓글</div>
        <div class="num"><%= cntComments %></div>
      </div>
    </div>
    <div class="col-6 col-md-3">
      <div class="card p-3 stat">
        <div class="text-muted small">눌린 좋아요(내 글)</div>
        <div class="num"><%= cntLikesReceived %></div>
      </div>
    </div>
    <div class="col-6 col-md-3">
      <div class="card p-3 stat">
        <div class="text-muted small">내가 누른 좋아요</div>
        <div class="num"><%= cntLikesGiven %></div>
      </div>
    </div>
  </div>

  <!-- 최근 글 -->
  <div class="card">
    <div class="card-header fw-bold">최근 작성 글</div>
    <div class="card-body p-0">
      <table class="table table-hover align-middle mb-0">
        <thead class="table-light">
          <tr>
            <th style="width:10%">게시판</th>
            <th>제목</th>
            <th style="width:14%; text-align:center;">날짜</th>
            <th style="width:10%; text-align:center;">좋아요</th>
            <th style="width:10%; text-align:center;">댓글</th>
            <th style="width:10%; text-align:center;">조회</th>
          </tr>
        </thead>
        <tbody>
        <%
          if (recentPosts.isEmpty()){
        %>
          <tr><td colspan="6" class="text-center text-muted py-4">작성한 글이 없습니다.</td></tr>
        <%
          } else {
            for (java.util.Map<String,Object> r : recentPosts){
              int pid = (Integer) r.get("POST_ID");
              String bt = String.valueOf(r.get("BOARD_TYPE"));
              String title = String.valueOf(r.get("TITLE"));
              String dt = String.valueOf(r.get("DT"));
              int views = (Integer) r.get("VIEWS");
              int likes = (Integer) r.get("LIKES");
              int cmt = (Integer) r.get("CMT");
        %>
          <tr>
            <td><span class="badge text-bg-success-subtle text-success-emphasis"><%= esc(bt) %></span></td>
            <td><a class="text-decoration-none" href="<%=ctx%>/postView.jsp?postId=<%=pid%>"><%= esc(title) %></a></td>
            <td class="text-center"><%= esc(dt) %></td>
            <td class="text-center"><i class="bi bi-heart-fill me-1"></i><%= likes %></td>
            <td class="text-center"><i class="bi bi-chat-dots me-1"></i><%= cmt %></td>
            <td class="text-center"><%= views %></td>
          </tr>
        <%
            }
          }
        %>
        </tbody>
      </table>
    </div>
    <div class="card-footer d-flex gap-2">
      <a class="btn btn-sm btn-outline-success" href="<%=ctx%>/boardList.jsp?type=FREE&q=<%= URLEncoder.encode(u, "UTF-8") %>">자유글 더 보기</a>
      <a class="btn btn-sm btn-outline-success" href="<%=ctx%>/boardList.jsp?type=REVIEW&q=<%= URLEncoder.encode(u, "UTF-8") %>">후기글 더 보기</a>
    </div>
  </div>
</div>

<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
