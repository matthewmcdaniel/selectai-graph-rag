-- Enable resource principal so that DB users can access OCI resources without creds.

-- https://docs.oracle.com/en/cloud/paas/autonomous-database/serverless/adbsb/resource-principal.html#GUID-D4FEBDB0-B9CD-45B2-8DBE-A83EFE1DD8A2
EXEC DBMS_CLOUD_ADMIN.ENABLE_RESOURCE_PRINCIPAL(username => '<user>');
commit;


-- Validate resource principal, run as non-ADMIN if granting access to a non-ADMIN user.
SELECT grantee, table_name, grantor FROM ALL_TAB_PRIVS
   WHERE grantee = '<user>' 
        AND table_name = 'OCI$RESOURCE_PRINCIPAL' 
        AND table_schema = 'ADMIN';

-- If you are using ADMIN, use this
SELECT owner, credential_name 
FROM   dba_credentials 
WHERE credential_name = 'OCI$RESOURCE_PRINCIPAL' AND owner = 'ADMIN'; 

begin    
    -- Drop the profile in case it already exists
    dbms_cloud_ai.drop_profile(
        profile_name => 'graph_genai',
        force => true
    );    

    -- Create an AI profile that uses grok.
    dbms_cloud_ai.create_profile(
        profile_name => 'graph_genai',
        attributes =>
            '{"provider": "oci",
            "credential_name": "OCI$RESOURCE_PRINCIPAL",
            "region": "us-ashburn-1",
            "model": "xai.grok-3",
            "comments":"true",
            "object_list": [
                {"owner": "<user>", "name": "<GRAPH_NAME>"}
            ]
            }'
        );

end;

CREATE OR REPLACE FUNCTION analyze_data
RETURN CLOB
IS
 v_json CLOB;
 v_result CLOB;
BEGIN
SELECT JSON_ARRAYAGG(
         JSON_OBJECT(
           'column1' VALUE column1,
           'column2' VALUE column2
         )
         RETURNING CLOB
       ) INTO v_json
FROM (
  SELECT column1, SUM(column2) AS column2
  FROM GRAPH_TABLE("<user>"."<graph name>"
      MATCH (src IS "LABEL1") -[e IS "LABEL2"]-> (dst IS "LABEL3")
      COLUMNS (src."ATTRIBUTE1" AS column1, e."ATTRIBUTE2" AS column2))
  GROUP BY column1
  ORDER BY column2 DESC
);
SELECT DBMS_CLOUD_AI.GENERATE(
    prompt       => 'Based on the data inserted here, what are the top 3 accounts in terms of amount withdrawn: ' || v_json,
    profile_name => 'graph_genai',
    action       => 'chat')
  INTO v_result
  FROM dual;
return v_result;
END;
/

SELECT analyze_data FROM dual;
