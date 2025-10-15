<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="JDBC.DBconnect" %>
<%@ page import="java.net.URLEncoder" %>

<%
request.setCharacterEncoding("UTF-8");
String ctx = request.getContextPath();

String userId   = request.getParameter("userId");
String password = request.getParameter("password");
String password2= request.getParameter("password2");
String name     = request.getParameter("name");
String email    = request.getParameter("email");
String redirect = request.getParameter("redirect");
if (redirect == null || redirect.trim().isEmpty()) redirect = ctx + "/auth/login.jsp";

String err = null;
if (userId==null||password==null||password2==null||name==null||email==null
    || userId.isEmpty()||password.isEmpty()||name.isEmpty()||email.isEmpty()){
  err = "필수 항목이 누락되었습니다.";
} else if (!password.equals(password2)){
  err = "비밀번호가 일치하지 않습니다.";
}

if (err != null){
  response.sendRedirect(ctx + "/auth/join.jsp?err=" + URLEncoder.encode(err,"UTF-8") +
                        "&redirect=" + URLEncoder.encode(redirect,"UTF-8"));
  return;
}

Connection conn = null;
PreparedStatement ps = null;
ResultSet rs = null;

try {
  conn = DBconnect.getConnection();

  // 중복 아이디 체크
  ps = conn.prepareStatement("SELECT COUNT(*) FROM MEMBERS WHERE USER_ID=?");
  ps.setString(1, userId);
  rs = ps.executeQuery();
  rs.next();
  if (rs.getInt(1) > 0){
    rs.close(); ps.close();
    String msg = "이미 사용 중인 아이디입니다.";
    response.sendRedirect(ctx + "/auth/join.jsp?err=" + URLEncoder.encode(msg,"UTF-8") +
                          "&redirect=" + URLEncoder.encode(redirect,"UTF-8"));
    return;
  }
  rs.close(); ps.close();

  // INSERT (ROLE은 기본값 USER)
  ps = conn.prepareStatement(
        "INSERT INTO MEMBERS (USER_ID, PASSWORD, NAME, EMAIL) VALUES (?, ?, ?, ?)");
  ps.setString(1, userId);
  ps.setString(2, password); // *지금은 평문 저장: 보안 기능은 나중에 해시로 교체*
  ps.setString(3, name);
  ps.setString(4, email);
  ps.executeUpdate();
  ps.close();

  // 가입 완료 → 로그인 페이지로
  String okMsg = URLEncoder.encode("회원가입이 완료되었습니다. 로그인 해주세요.", "UTF-8");
  response.sendRedirect(ctx + "/auth/login.jsp?msg=" + okMsg + "&redirect=" + URLEncoder.encode(redirect,"UTF-8"));

} catch(Exception e){
  e.printStackTrace();
  String msg = "회원가입 처리 중 오류가 발생했습니다.";
  response.sendRedirect(ctx + "/auth/join.jsp?err=" + URLEncoder.encode(msg,"UTF-8") +
                        "&redirect=" + URLEncoder.encode(redirect,"UTF-8"));
} finally {
  try { if (rs!=null) rs.close(); } catch(Exception ig){}
  try { if (ps!=null) ps.close(); } catch(Exception ig){}
  try { if (conn!=null) conn.close(); } catch(Exception ig){}
}
%>
