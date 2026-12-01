-- Requerimiento 62. Instalar en BM antes del backend con CodigoIcp.
-- Oracle 10g. ICP opcional sobre ubicacion vigente (MAX CODIGO_MOV_BIEN).
-- No modifica datos. Respaldar ambos procedimientos antes de ejecutar.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF

CREATE OR REPLACE PROCEDURE BM.SP_BM_REP_PLACA (
    p_CodigoEmpresa IN NUMBER,
    p_NumeroPlaca IN VARCHAR2,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER,
    p_CodigoIcp IN NUMBER DEFAULT 0
) AS
BEGIN
    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND NUMERO_PLACA = TRIM(p_NumeroPlaca)
       AND (NVL(p_CodigoIcp, 0) = 0 OR EXISTS (
           SELECT 1
             FROM BM.BM_MOV_BIENES IM
             JOIN BM.BM_DIR_BIEN IDR
               ON IDR.CODIGO_DIR_BIEN = IM.CODIGO_DIR_BIEN
              AND IDR.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
            WHERE IM.CODIGO_EMPRESA = BM_BIENES.CODIGO_EMPRESA
              AND IM.CODIGO_BIEN = BM_BIENES.CODIGO_BIEN
              AND IDR.CODIGO_ICP = p_CodigoIcp
              AND IM.CODIGO_MOV_BIEN = (
                  SELECT MAX(IX.CODIGO_MOV_BIEN)
                    FROM BM.BM_MOV_BIENES IX
                   WHERE IX.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
                     AND IX.CODIGO_BIEN = IM.CODIGO_BIEN)));

    OPEN p_ResultSet FOR
        SELECT B.CODIGO_BIEN,
               B.NUMERO_PLACA,
               A.DENOMINACION ARTICULO,
               BM.BM_ESPECIFICACIONES(B.CODIGO_BIEN) ESPECIFICACION,
               NVL(B.VALOR_INICIAL, 0) VALOR_INICIAL,
               NVL(B.VALOR_ACTUAL, B.VALOR_INICIAL) VALOR_ACTUAL,
               NVL(M.CODIGO_MOV_BIEN, 0) CODIGO_MOV_BIEN,
               M.TIPO_MOVIMIENTO,
               M.FECHA_MOVIMIENTO,
               NVL(M.CODIGO_DIR_BIEN, 0) CODIGO_DIR_BIEN,
               NVL(D.CODIGO_ICP, 0) CODIGO_ICP,
               NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION) UNIDAD_EJECUTORA,
               BM.BM_PKG_UTIL.GET_ESPECIFICACION_RESP(B.CODIGO_BIEN) RESPONSABLE_BIEN,
               DECODE(M.TIPO_MOVIMIENTO, 'D', 'DESINCORPORADO', 'E', 'EXCLUIDO', 'ACTIVO') ESTADO_OPERATIVO
          FROM BM.BM_BIENES B
          JOIN BM.BM_ARTICULOS A
            ON A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
          LEFT JOIN (
                SELECT X.CODIGO_EMPRESA,
                       X.CODIGO_BIEN,
                       MAX(X.CODIGO_MOV_BIEN) CODIGO_MOV_BIEN
                  FROM BM.BM_MOV_BIENES X
                 GROUP BY X.CODIGO_EMPRESA, X.CODIGO_BIEN
          ) LM
            ON LM.CODIGO_EMPRESA = B.CODIGO_EMPRESA
           AND LM.CODIGO_BIEN = B.CODIGO_BIEN
          LEFT JOIN BM.BM_MOV_BIENES M
            ON M.CODIGO_MOV_BIEN = LM.CODIGO_MOV_BIEN
          LEFT JOIN BM.BM_DIR_BIEN D
            ON D.CODIGO_DIR_BIEN = M.CODIGO_DIR_BIEN
          LEFT JOIN PRE.PRE_INDICE_CAT_PRG P
            ON P.CODIGO_ICP = D.CODIGO_ICP
         WHERE B.CODIGO_EMPRESA = p_CodigoEmpresa
           AND B.NUMERO_PLACA = TRIM(p_NumeroPlaca)
       AND (NVL(p_CodigoIcp, 0) = 0 OR EXISTS (
           SELECT 1
             FROM BM.BM_MOV_BIENES IM
             JOIN BM.BM_DIR_BIEN IDR
               ON IDR.CODIGO_DIR_BIEN = IM.CODIGO_DIR_BIEN
              AND IDR.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
            WHERE IM.CODIGO_EMPRESA = B.CODIGO_EMPRESA
              AND IM.CODIGO_BIEN = B.CODIGO_BIEN
              AND IDR.CODIGO_ICP = p_CodigoIcp
              AND IM.CODIGO_MOV_BIEN = (
                  SELECT MAX(IX.CODIGO_MOV_BIEN)
                    FROM BM.BM_MOV_BIENES IX
                   WHERE IX.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
                     AND IX.CODIGO_BIEN = IM.CODIGO_BIEN)));

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_REP_FICHA (
    p_CodigoEmpresa IN NUMBER,
    p_NumeroPlaca IN VARCHAR2,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER,
    p_CodigoIcp IN NUMBER DEFAULT 0
) AS
    v_CodigoBien NUMBER;
BEGIN
    SELECT MAX(CODIGO_BIEN)
      INTO v_CodigoBien
      FROM BM.BM_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND NUMERO_PLACA = TRIM(p_NumeroPlaca)
       AND (NVL(p_CodigoIcp, 0) = 0 OR EXISTS (
           SELECT 1
             FROM BM.BM_MOV_BIENES IM
             JOIN BM.BM_DIR_BIEN IDR
               ON IDR.CODIGO_DIR_BIEN = IM.CODIGO_DIR_BIEN
              AND IDR.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
            WHERE IM.CODIGO_EMPRESA = BM_BIENES.CODIGO_EMPRESA
              AND IM.CODIGO_BIEN = BM_BIENES.CODIGO_BIEN
              AND IDR.CODIGO_ICP = p_CodigoIcp
              AND IM.CODIGO_MOV_BIEN = (
                  SELECT MAX(IX.CODIGO_MOV_BIEN)
                    FROM BM.BM_MOV_BIENES IX
                   WHERE IX.CODIGO_EMPRESA = IM.CODIGO_EMPRESA
                     AND IX.CODIGO_BIEN = IM.CODIGO_BIEN)));

    OPEN p_ResultSet FOR
        SELECT 'BIEN' SECCION,
               B.NUMERO_PLACA REFERENCIA,
               A.DENOMINACION DESCRIPCION,
               B.FECHA_INS FECHA,
               NVL(V.UNIDAD_TRABAJO, '') UNIDAD,
               NVL(V.RESPONSABLE_BIEN, '') OBSERVACION
          FROM BM.BM_BIENES B,
               BM.BM_ARTICULOS A,
               BM.BM_V_BM1 V
         WHERE A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
           AND V.CODIGO_BIEN(+) = B.CODIGO_BIEN
           AND B.CODIGO_EMPRESA = p_CodigoEmpresa
           AND B.CODIGO_BIEN = v_CodigoBien
        UNION ALL
        SELECT 'FOTO' SECCION,
               F.TITULO REFERENCIA,
               F.FOTO DESCRIPCION,
               F.FECHA_INS FECHA,
               '' UNIDAD,
               F.FOTO OBSERVACION
          FROM BM.BM_BIENES_FOTO F
         WHERE F.CODIGO_EMPRESA = p_CodigoEmpresa
           AND F.NUMERO_PLACA = TRIM(p_NumeroPlaca)
           AND v_CodigoBien IS NOT NULL
        UNION ALL
        SELECT 'DETALLE' SECCION,
               T.DESCRIPCION REFERENCIA,
               NVL(E.DESCRIPCION, D.ESPECIFICACION) DESCRIPCION,
               D.FECHA_INS FECHA,
               '' UNIDAD,
               D.ESPECIFICACION OBSERVACION
          FROM BM.BM_DETALLE_BIENES D,
               BM.BM_DESCRIPTIVAS T,
               BM.BM_DESCRIPTIVAS E
         WHERE T.DESCRIPCION_ID(+) = D.TIPO_ESPECIFICACION_ID
           AND E.DESCRIPCION_ID(+) = D.ESPECIFICACION_ID
           AND D.CODIGO_EMPRESA = p_CodigoEmpresa
           AND D.CODIGO_BIEN = v_CodigoBien
        UNION ALL
        SELECT 'MOVIMIENTO' SECCION,
               M.TIPO_MOVIMIENTO REFERENCIA,
               NVL(TM.DESCRIPCION, M.TIPO_MOVIMIENTO) DESCRIPCION,
               M.FECHA_MOVIMIENTO FECHA,
               NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION) UNIDAD,
               NVL(CM.DESCRIPCION, '') OBSERVACION
          FROM BM.BM_MOV_BIENES M,
               BM.BM_DIR_BIEN D,
               PRE.PRE_INDICE_CAT_PRG P,
               BM.BM_DESCRIPTIVAS TM,
               BM.BM_DESCRIPTIVAS CM
         WHERE D.CODIGO_DIR_BIEN(+) = M.CODIGO_DIR_BIEN
           AND P.CODIGO_ICP(+) = D.CODIGO_ICP
           AND TM.CODIGO(+) = M.TIPO_MOVIMIENTO
           AND TM.TITULO_ID(+) = 4
           AND CM.DESCRIPCION_ID(+) = M.CONCEPTO_MOV_ID
           AND M.CODIGO_EMPRESA = p_CodigoEmpresa
           AND M.CODIGO_BIEN = v_CodigoBien;

    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_BIEN = v_CodigoBien;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL SECCION FROM DUAL WHERE 1 = 0;
END;
/

DECLARE
    v_errores NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_errores FROM USER_ERRORS
     WHERE NAME IN ('SP_BM_REP_PLACA', 'SP_BM_REP_FICHA') AND TYPE = 'PROCEDURE';
    IF v_errores > 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Revisar USER_ERRORS: reportes BM invalidos');
    END IF;
END;
/
