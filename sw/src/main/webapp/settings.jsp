<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"
         import="java.sql.*,JDBC.DBconnect,java.net.URLEncoder"%>
<%!
  // ===== 유틸 =====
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
String uri = request.getRequestURI();
String qs  = request.getQueryString();
String redirect = uri + (qs != null ? "?" + qs : "");

String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin = "ADMIN".equalsIgnoreCase(sessionRole);

// NAV/아바타 공통 표기
String displayName = (sessionName != null && !sessionName.isBlank()) ? sessionName : sessionUser;
String badgeChar   = isAdmin ? "관" : initial(displayName); // 관리자면 '관'

// 로그인 체크
if (sessionUser == null) {
  response.sendRedirect(ctx + "/auth/login.jsp?redirect=" + URLEncoder.encode(redirect, "UTF-8"));
  return;
}

String action = request.getParameter("action");
String flash = null;

// ----------------------- AJAX: 닉네임 중복확인 -----------------------
if ("checkName".equals(action)) {
  response.setContentType("application/json; charset=UTF-8");
  if (isAdmin) { out.print("{\"ok\":false,\"exists\":false,\"lock\":true}"); return; }

  String name = request.getParameter("name");
  boolean exists = false;
  boolean ok = false;
  if (name != null) {
    name = name.trim();
    ok = name.length() >= 2 && name.length() <= 50;
    if (ok) {
      try (Connection c = DBconnect.getConnection();
           PreparedStatement p = c.prepareStatement(
             "SELECT 1 FROM MEMBERS WHERE UPPER(NAME)=UPPER(?) AND USER_ID<>?")) {
        p.setString(1, name);
        p.setString(2, sessionUser);
        try (ResultSet r = p.executeQuery()) { exists = r.next(); }
      } catch (Exception e) {/* ignore */}
    }
  }
  out.print("{\"ok\":" + (ok ? "true" : "false") + ",\"exists\":" + (exists ? "true" : "false") + "}");
  return;
}

// ----------------------- 동작 처리 -----------------------
Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

try {
  // 닉네임 변경 (ADMIN 잠금)
  if ("changeName".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
    if (isAdmin) {
      flash = "관리자 계정은 닉네임을 변경할 수 없습니다.";
    } else {
      String newName = request.getParameter("newName");
      if (newName == null) newName = "";
      newName = newName.trim();

      if (newName.length() < 2 || newName.length() > 50) {
        flash = "닉네임은 2~50자로 입력해 주세요.";
      } else {
        conn = DBconnect.getConnection();
        ps = conn.prepareStatement("SELECT 1 FROM MEMBERS WHERE UPPER(NAME)=UPPER(?) AND USER_ID<>?");
        ps.setString(1, newName);
        ps.setString(2, sessionUser);
        rs = ps.executeQuery();
        boolean dup = rs.next();
        rs.close(); ps.close();

        if (dup) {
          flash = "이미 사용 중인 닉네임입니다.";
        } else {
          ps = conn.prepareStatement("UPDATE MEMBERS SET NAME=? WHERE USER_ID=?");
          ps.setString(1, newName);
          ps.setString(2, sessionUser);
          int r = ps.executeUpdate();
          ps.close();
          if (r > 0) {
            session.setAttribute("userName", newName);
            displayName = newName;
            badgeChar   = isAdmin ? "관" : initial(displayName);
            flash = "닉네임이 변경되었습니다.";
          } else {
            flash = "닉네임 변경에 실패했습니다.";
          }
        }
        conn.close(); conn = null;
      }
    }
  }

  // 비밀번호 변경
  if ("changePw".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
    String curPw = request.getParameter("curPw");
    String newPw = request.getParameter("newPw");
    String newPw2= request.getParameter("newPw2");

    if (curPw == null || newPw == null || newPw2 == null || newPw.length() < 4 || !newPw.equals(newPw2)) {
      flash = "입력값을 확인하세요. (새 비밀번호 4자 이상 / 재확인 일치)";
    } else {
      conn = DBconnect.getConnection();
      ps = conn.prepareStatement("SELECT PASSWORD FROM MEMBERS WHERE USER_ID=?");
      ps.setString(1, sessionUser);
      rs = ps.executeQuery();
      boolean ok = false;
      if (rs.next()) ok = curPw.equals(rs.getString(1));
      rs.close(); ps.close();

      if (!ok) {
        flash = "현재 비밀번호가 일치하지 않습니다.";
      } else {
        ps = conn.prepareStatement("UPDATE MEMBERS SET PASSWORD=? WHERE USER_ID=?");
        ps.setString(1, newPw);  // 실제 운영은 해시 필수
        ps.setString(2, sessionUser);
        int r = ps.executeUpdate();
        ps.close();
        flash = (r > 0) ? "비밀번호가 변경되었습니다." : "비밀번호 변경에 실패했습니다.";
      }
      conn.close(); conn = null;
    }
  }

  // 회원 탈퇴 (익명화 → 계정 삭제)
  if ("deleteAccount".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
    String pw = request.getParameter("pw");
    String confirm = request.getParameter("confirm");

    if (pw == null || confirm == null || !"DELETE".equalsIgnoreCase(confirm.trim())) {
      flash = "입력값을 확인하세요. (확인 문구: DELETE)";
    } else {
      conn = DBconnect.getConnection();
      conn.setAutoCommit(false);
      try {
        // 1) ANON 계정 확보
        boolean hasAnon = false;
        ps = conn.prepareStatement("SELECT 1 FROM MEMBERS WHERE USER_ID='ANON'");
        rs = ps.executeQuery(); hasAnon = rs.next();
        rs.close(); ps.close();

        if (!hasAnon) {
          ps = conn.prepareStatement(
            "INSERT INTO MEMBERS (USER_ID,PASSWORD,NAME,EMAIL,ROLE) VALUES ('ANON','-','탈퇴한 사용자','-','USER')");
          ps.executeUpdate(); ps.close();
        }

        // 2) 본인이 누른 좋아요 삭제
        ps = conn.prepareStatement("DELETE FROM POST_LIKE WHERE USER_ID=?");
        ps.setString(1, sessionUser); ps.executeUpdate(); ps.close();

        // 3) 댓글/글 작성자 ANON으로 치환
        ps = conn.prepareStatement("UPDATE POST_COMMENT SET USER_ID='ANON' WHERE USER_ID=?");
        ps.setString(1, sessionUser); ps.executeUpdate(); ps.close();

        ps = conn.prepareStatement("UPDATE BOARD SET WRITER='ANON' WHERE WRITER=?");
        ps.setString(1, sessionUser); ps.executeUpdate(); ps.close();

        // 4) 계정 삭제(비번 검증)
        ps = conn.prepareStatement("DELETE FROM MEMBERS WHERE USER_ID=? AND PASSWORD=?");
        ps.setString(1, sessionUser); ps.setString(2, pw);
        int del = ps.executeUpdate(); ps.close();

        if (del > 0) {
          conn.commit();
          session.invalidate();
          out.println("<script>alert('탈퇴가 완료되었습니다. 남겨둔 글/댓글은 \"탈퇴한 사용자\"로 표시됩니다.'); location.href='" + ctx + "/index.jsp';</script>");
          return;
        } else {
          conn.rollback();
          flash = "비밀번호가 올바르지 않거나 탈퇴 처리에 실패했습니다.";
        }
      } catch (Exception ex) {
        if (conn != null) try { conn.rollback(); } catch (Exception ig) {}
        throw ex;
      } finally {
        if (conn != null) try { conn.setAutoCommit(true); } catch (Exception ig) {}
        if (conn != null) try { conn.close(); } catch (Exception ig) {}
        conn = null;
      }
    }
  }

} catch (Exception e) {
  e.printStackTrace();
  flash = "처리 중 오류가 발생했습니다.";
} finally {
  try { if (rs  != null) rs.close(); } catch (Exception ignore) {}
  try { if (ps  != null) ps.close(); } catch (Exception ignore) {}
  try { if (conn!= null) conn.close(); } catch (Exception ignore) {}
}
%>

<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>내 계정 - 영양제 커뮤니티</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;600;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
:root{
  --brand-700:#2e7d32; --brand-500:#43A047;
  --bg:#f6f8fb; --ink-900:#1f2937; --ink-600:#4b5563; --border:#e5e7eb;
}
body{ background:var(--bg); font-family:'Noto Sans KR',system-ui,-apple-system,Segoe UI,Roboto,sans-serif; color:var(--ink-900); }

/* NAV */
.navbar{ background:linear-gradient(90deg,var(--brand-500),var(--brand-700)); }
.navbar-brand{ font-weight:800; letter-spacing:.2px; }

/* NAV 이니셜 배지 (index와 동일 톤) */
.mini-badge{
  width:28px;height:28px;border-radius:999px;display:inline-flex;align-items:center;justify-content:center;
  font-weight:900;font-size:.9rem;color:#fff;background:linear-gradient(135deg,#34d399,#10b981);
  border:2px solid rgba(255,255,255,.55);
}
.nav-name{ color:#fff; font-weight:600; }

/* 페이지 헤더 큰 아바타 */
.avatar{
  width:72px;height:72px;border-radius:999px;display:inline-flex;align-items:center;justify-content:center;
  font-weight:800;font-size:1.4rem;color:#fff;background:linear-gradient(135deg,#34d399,#10b981);
}

/* 카드/폼 */
.section-card{ border:1px solid var(--border); border-radius:16px; background:#fff; box-shadow:0 10px 24px rgba(0,0,0,.05); }
.form-control:focus{ border-color:var(--brand-500); box-shadow:0 0 0 .25rem rgba(67,160,71,.15); }
.badge-chip{ border:1px dashed #c7e7cf; background:#f4fbf5; border-radius:999px; padding:.25rem .7rem; font-size:.85rem; }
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
        <li class="nav-item"><a class="nav-link" href="<%=ctx%>/boardList.jsp?type=REVIEW">후기</a></li>
      </ul>
      <!-- 오른쪽 사용자 영역 : 이니셜 배지 + 이름 + 로그아웃 -->
      <div class="d-flex align-items-center ms-auto">
        <span class="mini-badge me-2"><%= esc(badgeChar) %></span>
        <strong class="nav-name me-2"><%= esc(displayName) %></strong>
        <a class="btn btn-sm btn-light"
           href="<%=ctx%>/auth/logout.jsp?redirect=<%= URLEncoder.encode(redirect, "UTF-8") %>">로그아웃</a>
      </div>
    </div>
  </div>
</nav>

<div class="container py-4 py-md-5">

  <!-- 페이지 헤더: 큰 원형 아바타에도 동일 이니셜/관 적용 -->
  <div class="d-flex align-items-center gap-3 mb-4">
    <div class="avatar"><%= esc(badgeChar) %></div>
    <div>
      <h3 class="mb-1 fw-bold">내 계정</h3>
      <div class="text-muted">닉네임 변경, 비밀번호 변경, 회원 탈퇴</div>
    </div>
  </div>

  <% if (flash != null) { %>
    <div class="alert alert-info"><%= esc(flash) %></div>
  <% } %>

  <!-- 닉네임 변경 -->
  <div class="section-card p-3 p-md-4 mb-3">
    <h5 class="fw-bold mb-3"><i class="bi bi-person-badge me-1"></i> 닉네임 변경</h5>
    <% if (isAdmin) { %>
      <div class="alert alert-warning py-2">관리자 계정은 닉네임을 변경할 수 없습니다.</div>
    <% } %>
    <form method="post" action="<%=ctx%>/settings.jsp" onsubmit="return onSubmitName()">
      <input type="hidden" name="action" value="changeName">
      <div class="row g-3 align-items-center">
        <div class="col-12 col-md-8">
          <label class="form-label">새 닉네임</label>
          <div class="input-group">
            <input type="text" class="form-control" name="newName" id="newName"
                   pattern=".{2,50}" maxlength="50" required title="닉네임은 2~50자" placeholder="2~50자"
                   value="<%= esc(displayName) %>" <%= isAdmin ? "disabled" : "" %>>
            <button class="btn btn-outline-success" type="button" id="btnNameCheck" <%= isAdmin ? "disabled" : "" %>>중복확인</button>
            <button class="btn btn-success" type="submit" <%= isAdmin ? "disabled" : "" %>><i class="bi bi-check2 me-1"></i> 변경</button>
          </div>
          <div class="form-text" id="nameMsg"></div>
        </div>
      </div>
    </form>
  </div>

  <!-- 비밀번호 변경 -->
  <div class="section-card p-3 p-md-4 mb-3">
    <h5 class="fw-bold mb-3"><i class="bi bi-shield-lock me-1"></i> 비밀번호 변경</h5>
    <form method="post" action="<%=ctx%>/settings.jsp" onsubmit="return validatePw()">
      <input type="hidden" name="action" value="changePw">
      <div class="row g-3">
        <div class="col-12 col-md-4">
          <label class="form-label">현재 비밀번호</label>
          <input type="password" name="curPw" class="form-control" required pattern=".{4,}" title="4자 이상 입력">
        </div>
        <div class="col-12 col-md-4">
          <label class="form-label">새 비밀번호</label>
          <input type="password" name="newPw" id="newPw" class="form-control" required pattern=".{4,}" title="4자 이상 입력">
        </div>
        <div class="col-12 col-md-4">
          <label class="form-label">새 비밀번호 확인</label>
          <input type="password" name="newPw2" id="newPw2" class="form-control" required pattern=".{4,}" title="4자 이상 입력">
        </div>
      </div>
      <div class="mt-3">
        <button class="btn btn-success"><i class="bi bi-check2 me-1"></i> 변경</button>
      </div>
    </form>
  </div>

  <!-- 회원 탈퇴 -->
  <div class="section-card p-3 p-md-4">
    <h5 class="fw-bold mb-3 text-danger"><i class="bi bi-exclamation-triangle me-1"></i> 회원 탈퇴</h5>
    <p class="text-muted small mb-3">
      탈퇴 시 계정은 삭제되며, 작성한 글/댓글은 <span class="badge-chip">탈퇴한 사용자</span>로 표시됩니다. (본인이 누른 좋아요는 삭제됩니다)
    </p>
    <form method="post" action="<%=ctx%>/settings.jsp" onsubmit="return confirmDelete()">
      <input type="hidden" name="action" value="deleteAccount">
      <div class="row g-3">
        <div class="col-12 col-md-4">
          <label class="form-label">비밀번호</label>
          <input type="password" name="pw" class="form-control" required pattern=".{4,}" title="4자 이상 입력">
        </div>
        <div class="col-12 col-md-4">
          <label class="form-label">확인 문구</label>
          <input type="text" name="confirm" class="form-control" placeholder="DELETE" required>
        </div>
      </div>
      <div class="mt-3">
        <button class="btn btn-outline-danger"><i class="bi bi-person-x me-1"></i> 탈퇴하기</button>
      </div>
    </form>
  </div>

</div>

<script>
let nameOK = false;
const btnCheck = document.getElementById('btnNameCheck');
const nameInput = document.getElementById('newName');

if (btnCheck) {
  btnCheck.addEventListener('click', async () => {
    const name = (nameInput ? nameInput.value.trim() : '');
    const msg  = document.getElementById('nameMsg');
    nameOK = false;
    if (btnCheck.disabled || !nameInput || nameInput.disabled) {
      msg.textContent = '관리자 계정은 닉네임을 변경할 수 없습니다.'; msg.style.color = '#ef4444'; return;
    }
    if (name.length < 2) { msg.textContent = '닉네임은 2자 이상 입력하세요.'; msg.style.color = '#ef4444'; return; }
    try{
      const res = await fetch('<%=ctx%>/settings.jsp?action=checkName&name=' + encodeURIComponent(name), {cache:'no-store'});
      const data = await res.json();
      if (data.lock){ msg.textContent='관리자 계정은 닉네임을 변경할 수 없습니다.'; msg.style.color='#ef4444'; return; }
      if (!data.ok){ msg.textContent='형식이 올바르지 않습니다.'; msg.style.color='#ef4444'; return; }
      if (data.exists){ msg.textContent='이미 사용 중인 닉네임입니다.'; msg.style.color='#ef4444'; }
      else { msg.textContent='사용 가능한 닉네임입니다.'; msg.style.color='#22c55e'; nameOK = true; }
    }catch(e){
      msg.textContent='확인 중 오류가 발생했습니다.'; msg.style.color='#ef4444';
    }
  });
}
function onSubmitName(){
  if (nameInput && nameInput.disabled) { alert('관리자 계정은 닉네임을 변경할 수 없습니다.'); return false; }
  if (!nameOK){ return confirm('중복확인을 하지 않았습니다. 그대로 변경을 시도할까요?'); }
  return true;
}
function validatePw(){
  const a = document.getElementById('newPw').value;
  const b = document.getElementById('newPw2').value;
  if (a !== b){ alert('새 비밀번호가 일치하지 않습니다.'); return false; }
  if (a.length < 4){ alert('새 비밀번호는 4자 이상이어야 합니다.'); return false; }
  return true;
}
function confirmDelete(){ return confirm('정말 탈퇴하시겠어요? 탈퇴 후에는 되돌릴 수 없습니다.'); }
</script>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
