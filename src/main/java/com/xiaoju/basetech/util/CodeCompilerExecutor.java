package com.xiaoju.basetech.util;

import com.github.javaparser.utils.Log;
import com.xiaoju.basetech.entity.CoverageReportEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpEntity;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import org.springframework.web.client.RestTemplate;

import java.util.HashMap;
import java.util.concurrent.TimeoutException;

import static com.xiaoju.basetech.util.Constants.LOG_PATH;


/**
 * @description:
 * @author: charlynegaoweiwei
 * @time: 2020/4/28 4:59 下午
 */
@Component
public class CodeCompilerExecutor {

    public void compileCode(CoverageReportEntity coverageReport) {
        String logFile = coverageReport.getLogFile().replace(LocalIpUtils.getTomcatBaseUrl()+"logs/", LOG_PATH);
        Log.info("compileCode logFile:{}", coverageReport.getNowLocalPath());
        String[] compileCmd = new String[]{"cd " + coverageReport.getNowLocalPath() + "&&mvn clean compile " +
                (StringUtils.isEmpty(coverageReport.getEnvType()) ? "" : "-P=" + coverageReport.getEnvType()) + ">>" + logFile};
        try {
            int exitCode = CmdExecutor.executeCmd(compileCmd, 600000L);
            if (exitCode != 0) {
                coverageReport.setRequestStatus(Constants.JobStatus.COMPILE_FAIL.val());
                coverageReport.setErrMsg("编译代码出错");
            } else {
                coverageReport.setRequestStatus(Constants.JobStatus.COMPILE_DONE.val());
            }
        } catch (TimeoutException e) {
            coverageReport.setRequestStatus(Constants.JobStatus.COMPILE_FAIL.val());
            coverageReport.setErrMsg("编译代码超过了10分钟");
        } catch (Exception e) {
            coverageReport.setErrMsg("编译代码发生未知错误");
            coverageReport.setRequestStatus(Constants.JobStatus.COMPILE_FAIL.val());
        }
    }

    public static void main(String[] args) {
        //String url = "http://10.10.192.152:8899/cov/triggerEnvCov";
        String url = "http://10.10.20.109:8899/cov/triggerEnvCov";

        // 构建JSON数据
        String jsonData = "{\n" +
                "\t\"uuid\": \"used\",\n" +
                "\t\"type\": 1,\n" +
                "\t\"gitUrl\": \"http://10.10.192.116:8090/used-mall/ninebot-admin-used.git\",\n" +
                "\t\"subModule\": \"\",\n" +
                "\t\"baseVersion\": \"master\",\n" +
                "\t\"nowVersion\": \"test\",\n" +
                "\t\"address\": \"10.5.109.194\",\n" +
                "\t\"port\": \"18513\"\n" +
                "}";

        // 设置请求头，指定内容类型为JSON

        // 使用RestTemplate发送请求
        RestTemplate restTemplate = new RestTemplate();
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);

        HttpEntity<String> entity = new HttpEntity<>(jsonData, headers);

        try {
            ResponseEntity<String> response = restTemplate.postForEntity(url, entity, String.class);
            System.out.println("HTTP post Response: " + response.getBody());
        } catch (Exception e) {
            System.err.println("请求失败: " + e.getMessage());
        }

    }

}