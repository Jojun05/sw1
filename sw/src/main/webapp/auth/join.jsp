<%@ page language="java"
    import="java.sql.*,JDBC.DBconnect,java.net.URLEncoder"
    pageEncoding="UTF-8"%>
<%
request.setCharacterEncoding("UTF-8");
String ctx = request.getContextPath();
String action = request.getParameter("action");

// 세션(헤더 표시용: index와 동일)
String sessionUser = (String) session.getAttribute("userId");
String sessionName = (String) session.getAttribute("userName");

// redirect 목적지(있으면 유지, 없으면 메인)
String redirect = request.getParameter("redirect");
if (redirect == null || redirect.isBlank())
    redirect = ctx + "/index.jsp";

/* ---------- 1) AJAX: 아이디 중복확인 ---------- */
if ("checkId".equals(action)) {
    response.setContentType("application/json; charset=UTF-8");
    String userId = request.getParameter("userId");
    boolean exists = false;
    if (userId != null && !userId.trim().isEmpty()) {
        try (Connection c = DBconnect.getConnection();
             PreparedStatement p = c.prepareStatement("SELECT 1 FROM MEMBERS WHERE USER_ID=?")) {
            p.setString(1, userId.trim());
            try (ResultSet r = p.executeQuery()) { exists = r.next(); }
        } catch (Exception e) { e.printStackTrace(); }
    }
    out.print("{\"ok\":true,\"exists\":" + (exists ? "true" : "false") + "}");
    return;
}

/* ---------- 2) AJAX: 이메일 중복확인 ---------- */
if ("checkEmail".equals(action)) {
    response.setContentType("application/json; charset=UTF-8");
    String email = request.getParameter("email");
    boolean exists = false;
    if (email != null && !email.trim().isEmpty()) {
        try (Connection c = DBconnect.getConnection();
             PreparedStatement p = c.prepareStatement("SELECT 1 FROM MEMBERS WHERE EMAIL=?")) {
            p.setString(1, email.trim());
            try (ResultSet r = p.executeQuery()) { exists = r.next(); }
        } catch (Exception e) { e.printStackTrace(); }
    }
    out.print("{\"ok\":true,\"exists\":" + (exists ? "true" : "false") + "}");
    return;
}

/* ---------- 3) 가입 처리(POST) ---------- */
if ("submit".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
    String userId = request.getParameter("userId");
    String password = request.getParameter("password");
    String emailId = request.getParameter("emailId");
    String emailDomain = request.getParameter("emailDomain");
    String emailDomainCustom = request.getParameter("emailDomainCustom");
    String phone = request.getParameter("phone");

    String email = null;
    if (emailId != null && !emailId.trim().isEmpty()) {
        if ("custom".equals(emailDomain))
            email = emailId.trim() + "@" + (emailDomainCustom == null ? "" : emailDomainCustom.trim());
        else
            email = emailId.trim() + "@" + emailDomain;
    }

    // 기본 검증
    if (userId == null || userId.isBlank()
        || password == null || password.length() < 4
        || email == null || !email.contains("@")) {
        out.println("<script>alert('입력값을 확인하세요.'); history.back();</script>");
        return;
    }

    // 전화번호 서버 검증(숫자 10~11자리)
    String phoneDigits = (phone == null) ? "" : phone.replaceAll("\\D", "");
    if (!phoneDigits.matches("\\d{10,11}")) {
        out.println("<script>alert('전화번호는 숫자만 10~11자리로 입력하세요.'); history.back();</script>");
        return;
    }

    try (Connection c = DBconnect.getConnection()) {
        // 아이디 중복
        try (PreparedStatement p = c.prepareStatement("SELECT 1 FROM MEMBERS WHERE USER_ID=?")) {
            p.setString(1, userId.trim());
            try (ResultSet r = p.executeQuery()) {
                if (r.next()) {
                    out.println("<script>alert('이미 존재하는 아이디입니다.'); history.back();</script>");
                    return;
                }
            }
        }
        // 이메일 중복
        try (PreparedStatement p = c.prepareStatement("SELECT 1 FROM MEMBERS WHERE EMAIL=?")) {
            p.setString(1, email.trim());
            try (ResultSet r = p.executeQuery()) {
                if (r.next()) {
                    out.println("<script>alert('이미 등록된 이메일입니다.'); history.back();</script>");
                    return;
                }
            }
        }
        // 저장 (PHONE 컬럼이 DB에 없다면 그대로 생략됨)
        try (PreparedStatement p = c.prepareStatement(
            "INSERT INTO MEMBERS (USER_ID,PASSWORD,NAME,EMAIL,ROLE,REG_DATE) VALUES (?,?,?,?, 'USER', SYSDATE)")) {
            p.setString(1, userId.trim());
            p.setString(2, password); // 실제 서비스는 BCrypt 등 해시 필수
            p.setString(3, userId.trim()); // NAME 미입력 → 아이디로 저장
            p.setString(4, email.trim());
            int r = p.executeUpdate();
            if (r > 0) {
                out.println("<script>alert('회원가입 성공! 로그인 해주세요.'); location.href='" + ctx + "/auth/login.jsp?redirect="
                        + URLEncoder.encode(redirect, "UTF-8") + "';</script>");
            } else {
                out.println("<script>alert('회원가입 실패'); history.back();</script>");
            }
        }
    } catch (SQLIntegrityConstraintViolationException e) {
        out.println("<script>alert('아이디 또는 이메일이 이미 존재합니다.'); history.back();</script>");
    } catch (Exception e) {
        e.printStackTrace();
        out.println("<script>alert('회원가입 처리 중 오류가 발생했습니다.'); history.back();</script>");
    }
    return;
}
%>
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>회원가입</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;800&display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
<style>
:root {
  --brand-700:#2e7d32; --brand-500:#43A047; --brand-100:#e9f6ec;
  --ink-900:#1f2937; --ink-700:#374151; --ink-400:#94a3b8;
  --bg:#f6f8fb; --card:#ffffff; --border:#e5e7eb;
}
body{ background:var(--bg); color:var(--ink-900);
  font-family:'Noto Sans KR', system-ui, -apple-system, Segoe UI, Roboto, sans-serif; line-height:1.55; }
.navbar{ background:linear-gradient(90deg, var(--brand-500), var(--brand-700)); }
.navbar-brand{ font-weight:800; letter-spacing:.2px; }
.card{ border:1px solid var(--border); border-radius:16px; box-shadow:0 16px 36px rgba(0,0,0,.06); }
.form-label{ font-weight:700; color:var(--ink-700); }
.form-control:focus{ border-color:var(--brand-500); box-shadow:0 0 0 4px rgba(67,160,71,.12); }
.hint{ font-size:12px; color:var(--ink-400); }
</style>
</head>
<body>

<nav class="navbar navbar-expand-lg navbar-dark">
  <div class="container">
    <a class="navbar-brand" href="<%=ctx%>/index.jsp"><i class="bi bi-capsule me-1"></i>VITALINK</a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#topNav">
      <span class="navbar-toggler-icon"></span>
    </button>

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
          <a href="<%=ctx%>/auth/login.jsp?redirect=<%=URLEncoder.encode(redirect, "UTF-8")%>" class="btn btn-sm btn-light me-2">로그인</a>
          <a href="<%=ctx%>/auth/join.jsp?redirect=<%=URLEncoder.encode(redirect, "UTF-8")%>" class="btn btn-sm btn-outline-light">회원가입</a>
        <%
          } else {
        %>
          <span class="me-3 fw-semibold"><%=sessionName%>님 환영합니다!</span>
          <a href="<%=ctx%>/auth/logout.jsp?redirect=<%=URLEncoder.encode(redirect, "UTF-8")%>" class="btn btn-sm btn-light">로그아웃</a>
        <%
          }
        %>
      </div>
    </div>
  </div>
</nav>

<div class="container py-5">
  <div class="row justify-content-center">
    <div class="col-12 col-md-8 col-lg-6">
      <div class="card border-0 shadow-lg rounded-4 p-4 p-md-5">
        <h3 class="fw-bold mb-4">회원가입</h3>

        <form method="post" action="<%=ctx%>/auth/join.jsp" onsubmit="return handleSubmit()">
          <input type="hidden" name="action" value="submit">
          <input type="hidden" name="redirect" value="<%=redirect%>">

          <!-- 아이디 + 중복확인 -->
          <div class="mb-3">
            <label class="form-label">아이디</label>
            <div class="input-group">
              <input type="text" class="form-control" name="userId" id="userId" maxlength="50" required placeholder="아이디를 입력하세요">
              <button class="btn btn-outline-success" type="button" id="btnIdCheck">
                <i class="bi bi-search"></i> 중복확인
              </button>
            </div>
            <div id="idMsg" class="hint mt-1"></div>
          </div>

          <!-- 비밀번호 / 확인 -->
          <div class="mb-3">
            <label class="form-label">비밀번호</label>
            <input type="password" class="form-control" name="password" id="password"
                   required pattern=".{4,}" title="비밀번호는 4자 이상 입력하세요" placeholder="비밀번호(4자 이상)">
          </div>
          <div class="mb-3">
            <label class="form-label">비밀번호 확인</label>
            <input type="password" class="form-control" id="password2"
                   required pattern=".{4,}" title="비밀번호는 4자 이상 입력하세요" placeholder="비밀번호 재입력">
            <div id="pwMsg" class="hint mt-1"></div>
          </div>

          <!-- 이메일 + 중복확인 -->
          <div class="mb-3">
            <label class="form-label">이메일</label>
            <div class="row g-2 align-items-center">
              <div class="col-5">
                <input type="text" class="form-control" id="emailId" name="emailId" placeholder="example" required>
              </div>
              <div class="col-auto">@</div>
              <div class="col-4">
                <select class="form-select" id="emailDomain" name="emailDomain" onchange="toggleCustomDomain()">
                  <option value="naver.com">naver.com</option>
                  <option value="gmail.com">gmail.com</option>
                  <option value="daum.net">daum.net</option>
                  <option value="custom">직접 입력</option>
                </select>
              </div>
              <div class="col-3 d-grid">
                <button class="btn btn-outline-success" type="button" id="btnEmailCheck">
                  <i class="bi bi-envelope-check"></i> 확인
                </button>
              </div>
            </div>
            <input type="text" class="form-control mt-2" id="emailDomainCustom" name="emailDomainCustom"
                   placeholder="도메인 직접 입력 (예: mydomain.com)" style="display:none;">
            <div id="emailMsg" class="hint mt-1"></div>
          </div>

          <!-- 전화번호 (숫자만, 하이픈 X) -->
          <div class="mb-2">
            <label class="form-label">전화번호</label>
            <input type="tel" class="form-control" id="phone" name="phone"
                   placeholder="01012345678" required inputmode="numeric"
                   maxlength="11" pattern="[0-9]{10,11}"
                   title="하이픈 없이 숫자만 10~11자리"
                   oninput="this.value = this.value.replace(/\\D/g,'');">
            <div class="hint mt-1">하이픈 없이 숫자만 입력 (예: 01012345678)</div>
          </div>

          <!-- 버튼 영역: 가입 / 취소 -->
          <div class="d-grid d-sm-flex gap-2 mt-3">
            <button class="btn btn-success flex-grow-1 py-2 fw-bold" type="submit">
              <i class="bi bi-person-plus me-1"></i>회원가입
            </button>
            <button class="btn btn-outline-secondary py-2 fw-semibold" type="button" onclick="handleCancel()">
              <i class="bi bi-x-circle me-1"></i>취소
            </button>
          </div>
        </form>

      </div>
    </div>
  </div>
</div>

<script>
  const ctx = "<%=ctx%>";
  let idOK = false, emailOK = false;

  function toggleCustomDomain(){
    const sel = document.getElementById('emailDomain');
    const custom = document.getElementById('emailDomainCustom');
    if (sel.value === 'custom') custom.style.display='block';
    else { custom.style.display='none'; custom.value=''; }
  }
  function buildEmail(){
    const id = document.getElementById('emailId').value.trim();
    const sel = document.getElementById('emailDomain').value;
    const custom = document.getElementById('emailDomainCustom').value.trim();
    if (!id) return "";
    const domain = (sel==='custom') ? custom : sel;
    if (!domain) return "";
    return id + "@" + domain;
  }
  function checkPwMatch(){
    const p1 = document.getElementById('password').value;
    const p2 = document.getElementById('password2').value;
    const msg = document.getElementById('pwMsg');
    if (!p1 || !p2){ msg.textContent=''; return false; }
    if (p1 !== p2){ msg.textContent='비밀번호가 일치하지 않습니다.'; msg.style.color='#ef4444'; return false; }
    msg.textContent='비밀번호가 일치합니다.'; msg.style.color='#22c55e'; return true;
  }
  document.getElementById('password').addEventListener('input', checkPwMatch);
  document.getElementById('password2').addEventListener('input', checkPwMatch);

  // 아이디 중복확인
  document.getElementById('btnIdCheck').addEventListener('click', async ()=>{
    const userId = document.getElementById('userId').value.trim();
    const msg = document.getElementById('idMsg'); idOK=false;
    if (!userId){ msg.textContent='아이디를 입력하세요.'; msg.style.color='#ef4444'; return; }
    try{
      const url = ctx + "/auth/join.jsp?action=checkId&userId=" + encodeURIComponent(userId);
      const res = await fetch(url, {cache:'no-store'}); const data = await res.json();
      if (data.exists){ msg.textContent='이미 사용 중인 아이디입니다.'; msg.style.color='#ef4444'; }
      else { msg.textContent='사용 가능한 아이디입니다.'; msg.style.color='#22c55e'; idOK=true; }
    }catch(e){ msg.textContent='확인 중 오류가 발생했습니다.'; msg.style.color='#ef4444'; }
  });

  // 이메일 중복확인
  document.getElementById('btnEmailCheck').addEventListener('click', async ()=>{
    const email = buildEmail();
    const msg = document.getElementById('emailMsg'); emailOK=false;
    if (!email){ msg.textContent='이메일을 완성해 주세요.'; msg.style.color='#ef4444'; return; }
    try{
      const url = ctx + "/auth/join.jsp?action=checkEmail&email=" + encodeURIComponent(email);
      const res = await fetch(url, {cache:'no-store'}); const data = await res.json();
      if (data.exists){ msg.textContent='이미 등록된 이메일입니다.'; msg.style.color='#ef4444'; }
      else { msg.textContent='사용 가능한 이메일입니다.'; msg.style.color='#22c55e'; emailOK=true; }
    }catch(e){ msg.textContent='확인 중 오류가 발생했습니다.'; msg.style.color='#ef4444'; }
  });

  function handleSubmit(){
    if (!checkPwMatch()){ alert('비밀번호를 확인해 주세요.'); return false; }
    if (!idOK){ alert('아이디 중복확인을 해 주세요.'); return false; }
    if (!emailOK){ alert('이메일 중복확인을 해 주세요.'); return false; }

    // 전화번호 최종 정규식 검증(숫자만 10~11자리)
    const phoneEl = document.getElementById('phone');
    phoneEl.value = phoneEl.value.replace(/\D/g,'').trim();
    if (!/^\d{10,11}$/.test(phoneEl.value)){
      alert('전화번호는 하이픈 없이 숫자 10~11자리로 입력하세요.');
      phoneEl.focus();
      return false;
    }
    return true;
  }

  // 취소 버튼: redirect 우선, 없으면 referrer, 최종 메인
  function handleCancel(){
    const params = new URLSearchParams(location.search);
    const red = params.get('redirect');
    if (red) location.href = red;
    else if (document.referrer) location.href = document.referrer;
    else location.href = ctx + '/index.jsp';
  }
</script>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
