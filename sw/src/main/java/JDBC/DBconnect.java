package JDBC;

import java.sql.Connection;
import java.sql.DriverManager;

public class DBconnect {
	public static Connection getConnection() throws Exception {
		Class.forName("oracle.jdbc.OracleDriver");
		Connection con = DriverManager.getConnection("jdbc:oracle:thin:@//localhost:1521/xe", "system", "1234");
		System.out.println("DB에 접속되었습니다.");
		return con;
	}

}