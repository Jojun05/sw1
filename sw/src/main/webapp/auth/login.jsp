<%@ page language="java" import="java.sql.*,JDBC.DBconnect,java.net.URLEncoder" pageEncoding="UTF-8"%>
<%
request.setCharacterEncoding("UTF-8");
String ctx = request.getContextPath();
String action = request.getParameter("action");
String redirect = request.getParameter("redirect");
if (redirect == null || redirect.isBlank()) redirect = ctx + "/index.jsp";

// 헤더용 세션 (index 헤더 유지)
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");

if ("submit".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
    String userId = request.getParameter("userId");
    String password = request.getParameter("password");

    if (userId == null || userId.isBlank() || password == null || password.isBlank()) {
        out.println("<script>alert('아이디/비밀번호를 입력하세요.'); history.back();</script>");
        return;
    }

    try (Connection c = DBconnect.getConnection();
         PreparedStatement p = c.prepareStatement(
           "SELECT USER_ID, NAME, ROLE FROM MEMBERS WHERE USER_ID=? AND PASSWORD=?")) {
        p.setString(1, userId.trim());
        p.setString(2, password); // 실제 서비스는 BCrypt 등 해시 사용
        try (ResultSet r = p.executeQuery()) {
            if (r.next()) {
                session.setAttribute("userId", r.getString("USER_ID"));
                session.setAttribute("userName", r.getString("NAME"));
                session.setAttribute("userRole", r.getString("ROLE"));
                response.sendRedirect(redirect);
                return;
            } else {
                out.println("<script>alert('아이디 또는 비밀번호가 올바르지 않습니다.'); history.back();</script>");
                return;
            }
        }
    } catch(Exception e) {
        e.printStackTrace();
        out.println("<script>alert('로그인 처리 중 오류가 발생했습니다.'); history.back();</script>");
        return;
    }
}
%>
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>로그인</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;600;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
  :root{ --brand-700:#2e7d32; --brand-500:#43A047; --bg:#f6f8fb; --border:#e5e7eb; --ink-700:#374151;}
  body{ background:var(--bg); font-family:'Noto Sans KR',system-ui,-apple-system,Segoe UI,Roboto,sans-serif;}
  .navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
  .navbar-brand{ font-weight:800; letter-spacing:.2px; }
  .card{ border:1px solid var(--border); border-radius:16px; box-shadow:0 16px 36px rgba(0,0,0,.06); }
  .form-label{ font-weight:700; color:var(--ink-700); }
  .form-control:focus{ border-color:var(--brand-500); box-shadow:0 0 0 4px rgba(67,160,71,.12);}
</style>
</head>
<body>
<nav class="navbar navbar-expand-lg navbar-dark">
  <div class="container">
    <a class="navbar-brand" href="<%=ctx%>/index.jsp"><i class="bi bi-capsule me-1"></i>VITALINK</a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#topNav"><span class="navbar-toggler-icon"></span></button>
    <div class="collapse navbar-collapse" id="topNav">
      <ul class="navbar-nav me-auto mb-2 mb-lg-0">
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=FREE">자유게시판</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기</a></li>
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=NOTICE">공지사항</a></li>
      </ul>
      <div class="d-flex align-items-center">
        <%
        if (sessionUser == null) {
        %>
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%=URLEncoder.encode(redirect,"UTF-8")%>" class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp?redirect=<%=URLEncoder.encode(redirect,"UTF-8")%>" class="btn btn-sm btn-outline-light">회원가입</a>
        <%
        } else {
        %>
          <span class="me-3 fw-semibold"><%=sessionName%>님 환영합니다!</span>
          <a href="<%=ctx%>/auth/logout.jsp?redirect=<%=URLEncoder.encode(redirect,"UTF-8")%>" class="btn btn-sm btn-light">로그아웃</a>
        <%
        }
        %>
      </div>
    </div>
  </div>
</nav>

<div class="container py-5">
  <div class="row justify-content-center">
    <div class="col-12 col-md-8 col-lg-5">
      <div class="card p-4 p-md-5">
        <h3 class="fw-bold mb-4">로그인</h3>
        <form method="post" action="<%=ctx%>/auth/login.jsp">
          <input type="hidden" name="action" value="submit">
          <input type="hidden" name="redirect" value="<%=redirect%>">
          <div class="mb-3">
            <label class="form-label">아이디</label>
            <input type="text" class="form-control" name="userId" required maxlength="50" placeholder="아이디를 입력하세요">
          </div>
          <div class="mb-4">
            <label class="form-label">비밀번호</label>
            <input type="password" class="form-control" name="password" required placeholder="비밀번호를 입력하세요">
          </div>
          <div class="d-grid d-sm-flex gap-2">
            <button type="submit" class="btn btn-success flex-grow-1 fw-bold"><i class="bi bi-box-arrow-in-right me-1"></i>로그인</button>
            <a class="btn btn-outline-secondary fw-semibold" href="<%=redirect%>"><i class="bi bi-x-circle me-1"></i>취소</a>
          </div>
          <div class="mt-3 small">
            아직 회원이 아니신가요? <a class="link-success" href="<%=ctx%>/auth/join.jsp?redirect=<%=URLEncoder.encode(redirect,"UTF-8")%>">회원가입</a>
          </div>
        </form>
      </div>
    </div>
  </div>
</div>

<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
