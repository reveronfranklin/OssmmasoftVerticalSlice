-- R62. Catalogo especifico de reportes. No reemplaza el catalogo general de ubicaciones.
-- Oracle 10g. SP_BM_REP_ICP_LST: 17 caracteres.
CREATE OR REPLACE PROCEDURE BM.SP_BM_REP_ICP_LST (
    p_CodigoEmpresa IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
BEGIN
    SELECT COUNT(*) INTO p_TotalRecords
      FROM PRE.PRE_INDICE_CAT_PRG
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa;

    OPEN p_ResultSet FOR
        WITH HISTORIA AS (
            SELECT D.CODIGO_ICP, COUNT(*) TOTAL_MOVIMIENTOS
              FROM BM.BM_MOV_BIENES M
              JOIN BM.BM_DIR_BIEN D
                ON D.CODIGO_DIR_BIEN = M.CODIGO_DIR_BIEN
               AND D.CODIGO_EMPRESA = M.CODIGO_EMPRESA
             WHERE M.CODIGO_EMPRESA = p_CodigoEmpresa
             GROUP BY D.CODIGO_ICP
        ), ULTIMO AS (
            SELECT CODIGO_BIEN, MAX(CODIGO_MOV_BIEN) CODIGO_MOV_BIEN
              FROM BM.BM_MOV_BIENES
             WHERE CODIGO_EMPRESA = p_CodigoEmpresa
             GROUP BY CODIGO_BIEN
        ), ACTUAL AS (
            SELECT D.CODIGO_ICP, COUNT(*) BIENES_UBICADOS,
                   SUM(CASE WHEN NVL(M.TIPO_MOVIMIENTO, 'A') NOT IN ('D', 'E')
                            THEN 1 ELSE 0 END) BIENES_VIGENTES
              FROM ULTIMO U
              JOIN BM.BM_MOV_BIENES M
                ON M.CODIGO_MOV_BIEN = U.CODIGO_MOV_BIEN
               AND M.CODIGO_BIEN = U.CODIGO_BIEN
               AND M.CODIGO_EMPRESA = p_CodigoEmpresa
              JOIN BM.BM_BIENES B
                ON B.CODIGO_BIEN = M.CODIGO_BIEN
               AND B.CODIGO_EMPRESA = M.CODIGO_EMPRESA
              JOIN BM.BM_DIR_BIEN D
                ON D.CODIGO_DIR_BIEN = M.CODIGO_DIR_BIEN
               AND D.CODIGO_EMPRESA = M.CODIGO_EMPRESA
             GROUP BY D.CODIGO_ICP
        )
        SELECT P.CODIGO_ICP, P.ANO,
               NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION) UNIDAD_TRABAJO,
               NVL(H.TOTAL_MOVIMIENTOS, 0) TOTAL_MOVIMIENTOS,
               NVL(A.BIENES_UBICADOS, 0) BIENES_UBICADOS,
               NVL(A.BIENES_VIGENTES, 0) BIENES_VIGENTES
          FROM PRE.PRE_INDICE_CAT_PRG P
          LEFT JOIN HISTORIA H ON H.CODIGO_ICP = P.CODIGO_ICP
          LEFT JOIN ACTUAL A ON A.CODIGO_ICP = P.CODIGO_ICP
         WHERE P.CODIGO_EMPRESA = p_CodigoEmpresa
         ORDER BY CASE WHEN NVL(H.TOTAL_MOVIMIENTOS, 0) > 0 THEN 0 ELSE 1 END,
                  NVL(H.TOTAL_MOVIMIENTOS, 0) DESC,
                  P.ANO DESC,
                  NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION), P.CODIGO_ICP;
    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_ICP FROM DUAL WHERE 1 = 0;
END;
/
