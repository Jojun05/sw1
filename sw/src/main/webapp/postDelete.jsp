<%@ page language="java" contentType="text/html; charset=UTF-8"
         pageEncoding="UTF-8"
         import="java.sql.*,JDBC.DBconnect,java.net.URLEncoder" %>
<%!
  // HTML escape
  private String esc(String s){
    if (s == null) return "";
    return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
            .replace("\"","&quot;").replace("'","&#39;");
  }
  // JS 문자열 리터럴용 escape
  private String js(String s){
    if (s == null) return "";
    return s.replace("\\","\\\\").replace("'","\\'")
            .replace("\r","").replace("\n","\\n");
  }
%>
<%
request.setCharacterEncoding("UTF-8");

// 공통 컨텍스트/세션
String ctx         = request.getContextPath();
String sessionUser = (String) session.getAttribute("userId");
String sessionRole = String.valueOf(session.getAttribute("userRole"));
boolean isAdmin    = "ADMIN".equalsIgnoreCase(sessionRole);

// 파라미터
String redirectIn = request.getParameter("redirect");
int postId = 0;
try { postId = Integer.parseInt(request.getParameter("postId")); } catch (Exception ignore) {}

// 렌더링 분기 변수
boolean showConfirm = false;   // true면 확인 폼, false면 alert+redirect 스크립트
String alertMsg = null;        // 스크립트에서 띄울 메시지
String goUrl   = null;         // 이동할 URL

// --- 분기 결정 ---
boolean isPost = "POST".equalsIgnoreCase(request.getMethod());

// 1) 로그인 가드
if (sessionUser == null){
  String back = request.getRequestURI() + (request.getQueryString()==null ? "" : "?" + request.getQueryString());
  showConfirm = false;
  alertMsg = "로그인이 필요합니다.";
  goUrl = ctx + "/auth/login.jsp?redirect=" + URLEncoder.encode(back, "UTF-8");
}
// 2) GET: 확인 화면
else if (!isPost){
  if (postId <= 0){
    showConfirm = false;
    alertMsg = "잘못된 요청입니다.";
    goUrl = ctx + "/index.jsp";
  }else{
    showConfirm = true;  // 확인 폼 보여주기
  }
}
// 3) POST: 실제 삭제
else{
  if (postId <= 0){
    showConfirm = false;
    alertMsg = "잘못된 요청입니다.";
    goUrl = ctx + "/index.jsp";
  }else{
    Connection conn = null;
    PreparedStatement ps = null;
    ResultSet rs = null;
    String boardType = null;
    String writer = null;

    try{
      conn = DBconnect.getConnection();
      conn.setAutoCommit(false);

      // 대상 글 확인
      ps = conn.prepareStatement("SELECT BOARD_TYPE, WRITER FROM BOARD WHERE POST_ID=?");
      ps.setInt(1, postId);
      rs = ps.executeQuery();

      if (!rs.next()){
        alertMsg = "게시글을 찾을 수 없습니다.";
        goUrl = ctx + "/index.jsp";
      }else{
        boardType = rs.getString("BOARD_TYPE");
        writer    = rs.getString("WRITER");
        rs.close(); rs = null;
        ps.close(); ps = null;

        // 권한 체크
        if (!(isAdmin || sessionUser.equals(writer))){
          alertMsg = "삭제 권한이 없습니다.";
          goUrl = ctx + "/postView.jsp?postId=" + postId;
        }else{
          // 종속 데이터부터 삭제
          ps = conn.prepareStatement("DELETE FROM POST_LIKE WHERE POST_ID=?");
          ps.setInt(1, postId); ps.executeUpdate(); ps.close();

          ps = conn.prepareStatement("DELETE FROM POST_COMMENT WHERE POST_ID=?");
          ps.setInt(1, postId); ps.executeUpdate(); ps.close();

          ps = conn.prepareStatement("DELETE FROM BOARD WHERE POST_ID=?");
          ps.setInt(1, postId);
          int del = ps.executeUpdate(); ps.close();

          if (del < 1){
            alertMsg = "삭제에 실패했습니다.";
            goUrl = ctx + "/postView.jsp?postId=" + postId;
          }else{
            conn.commit();
            alertMsg = "삭제되었습니다.";
            goUrl = (redirectIn != null && !redirectIn.isBlank())
                      ? redirectIn
                      : (ctx + "/boardList.jsp?type=" + (boardType==null ? "FREE" : boardType));
          }
        }
      }
    }catch(Exception ex){
      try { if (conn != null) conn.rollback(); } catch(Exception ig){}
      alertMsg = "삭제 처리 중 오류가 발생했습니다.";
      goUrl = ctx + "/postView.jsp?postId=" + postId;
    }finally{
      try { if (rs  != null) rs.close(); } catch(Exception ig){}
      try { if (ps  != null) ps.close(); } catch(Exception ig){}
      try { if (conn!= null) conn.setAutoCommit(true); } catch(Exception ig){}
      try { if (conn!= null) conn.close(); } catch(Exception ig){}
    }
    showConfirm = false; // 결과 스크립트로 이동
  }
}
%>

<!DOCTYPE html>
<html lang="ko">
<head>
  <meta charset="UTF-8">
  <title>게시글 삭제</title>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <%-- 확인 화면에서만 부트스트랩이 필요하므로 그대로 포함(스크립트 분기는 영향 없음) --%>
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
  <link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
</head>
<body class="<%= showConfirm ? "bg-light" : "" %>">

<% if (showConfirm) { %>
  <!-- 확인 화면 (GET) -->
  <div class="container py-5">
    <div class="card shadow-sm">
      <div class="card-body">
        <h5 class="fw-bold mb-3">게시글을 삭제하시겠습니까?</h5>
        <p class="text-muted mb-4">삭제 후에는 되돌릴 수 없습니다.</p>

        <form method="post" action="<%=ctx%>/postDelete.jsp" onsubmit="return confirm('정말 삭제하시겠어요?');">
          <input type="hidden" name="postId" value="<%=postId%>">
          <% if (redirectIn != null) { %>
            <input type="hidden" name="redirect" value="<%=esc(redirectIn)%>">
          <% } %>
          <button class="btn btn-danger me-2"><i class="bi bi-trash3 me-1"></i>삭제</button>
          <a class="btn btn-secondary"
             href="<%= (redirectIn != null && !redirectIn.isBlank()) ? esc(redirectIn) : (ctx + "/postView.jsp?postId=" + postId) %>">취소</a>
        </form>
      </div>
    </div>
  </div>
<% } else { %>
  <!-- 결과 스크립트 (POST 또는 가드) -->
  <script>
    <%-- alertMsg가 없으면 무음 이동 --%>
    <% if (alertMsg != null && !alertMsg.isEmpty()) { %>
      alert('<%= js(alertMsg) %>');
    <% } %>
    location.href = '<%= js(goUrl != null ? goUrl : (ctx + "/index.jsp")) %>';
  </script>
<% } %>

</body>
</html>
