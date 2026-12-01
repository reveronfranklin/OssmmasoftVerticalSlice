-- R29. Ejecutar con permisos de despliegue sobre ADM y lectura de dependencias.
-- PRE_METAS no se requiere en esta entrega provisional sin POAM.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET SERVEROUTPUT ON
PROMPT POAM omitido provisionalmente por decision del usuario. El PDF avisa cuando hay datos POAM asociados.
@@SP_REP_PRECOMP_GET.sql
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM ALL_OBJECTS
     WHERE OWNER='ADM' AND OBJECT_NAME='SP_REP_PRECOMP_GET' AND STATUS='VALID';
    IF v_count<>1 THEN RAISE_APPLICATION_ERROR(-20002,'SP_REP_PRECOMP_GET no compilo. Consultar ALL_ERRORS.'); END IF;
END;
/
PROMPT SP instalado. Publicar backend antes de ejecutar la semilla MFO de R29.
