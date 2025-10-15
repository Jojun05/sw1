<%@ page language="java" pageEncoding="UTF-8"%>
<%
request.setCharacterEncoding("UTF-8");
String ctx = request.getContextPath();
String redirect = request.getParameter("redirect");
if (redirect == null || redirect.isBlank()) redirect = ctx + "/index.jsp";

session.invalidate();  // 세션 비우기
response.sendRedirect(redirect);
%>
