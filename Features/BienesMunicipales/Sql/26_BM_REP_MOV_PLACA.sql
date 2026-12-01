-- R62. Alinear cursores de reportes de movimientos con BmMovimientoResponse.
-- Solo agrega NRO_PLACA; conserva filtros y datos. Oracle 10g.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF

CREATE OR REPLACE PROCEDURE BM.SP_BM_REP_MOV_BIEN (
    p_CodigoEmpresa IN NUMBER,
    p_CodigoBien IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
BEGIN
    BM.SP_BM_MOV_GET_BIEN(p_CodigoEmpresa, p_CodigoBien, p_ResultSet, p_Message, p_TotalRecords);
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_REP_MOV_FILT (
    p_CodigoEmpresa IN NUMBER,
    p_TipoMovimiento IN VARCHAR2,
    p_FechaDesde IN DATE,
    p_FechaHasta IN DATE,
    p_CodigoIcp IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
BEGIN
    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_MOV_BIENES M,
           BM.BM_DIR_BIEN D
     WHERE D.CODIGO_DIR_BIEN(+) = M.CODIGO_DIR_BIEN
       AND M.CODIGO_EMPRESA = p_CodigoEmpresa
       AND (p_TipoMovimiento IS NULL OR M.TIPO_MOVIMIENTO = SUBSTR(p_TipoMovimiento, 1, 1))
       AND (p_FechaDesde IS NULL OR TRUNC(M.FECHA_MOVIMIENTO) >= TRUNC(p_FechaDesde))
       AND (p_FechaHasta IS NULL OR TRUNC(M.FECHA_MOVIMIENTO) <= TRUNC(p_FechaHasta))
       AND (NVL(p_CodigoIcp, 0) = 0 OR D.CODIGO_ICP = p_CodigoIcp);

    OPEN p_ResultSet FOR
        SELECT M.CODIGO_MOV_BIEN,
               M.CODIGO_BIEN,
               B.NUMERO_PLACA,
               B.NUMERO_PLACA NRO_PLACA,
               A.DENOMINACION ARTICULO,
               M.TIPO_MOVIMIENTO,
               TM.DESCRIPCION TIPO_MOVIMIENTO_DESC,
               M.FECHA_MOVIMIENTO,
               M.CODIGO_DIR_BIEN,
               NVL(D.CODIGO_ICP, 0) CODIGO_ICP,
               NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION) UNIDAD_EJECUTORA,
               NVL(M.CONCEPTO_MOV_ID, 0) CONCEPTO_MOV_ID,
               CM.DESCRIPCION CONCEPTO_MOVIMIENTO,
               NVL(M.CODIGO_SOL_MOV_BIEN, 0) CODIGO_SOL_MOV_BIEN,
               DECODE(M.TIPO_MOVIMIENTO, 'D', 1, 'E', 1, 0) ES_MOVIMIENTO_FINAL,
               M.EXTRA1,
               M.EXTRA2,
               M.EXTRA3
          FROM BM.BM_MOV_BIENES M,
               BM.BM_BIENES B,
               BM.BM_ARTICULOS A,
               BM.BM_DIR_BIEN D,
               PRE.PRE_INDICE_CAT_PRG P,
               BM.BM_DESCRIPTIVAS TM,
               BM.BM_DESCRIPTIVAS CM
         WHERE B.CODIGO_BIEN = M.CODIGO_BIEN
           AND A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
           AND D.CODIGO_DIR_BIEN(+) = M.CODIGO_DIR_BIEN
           AND P.CODIGO_ICP(+) = D.CODIGO_ICP
           AND TM.CODIGO(+) = M.TIPO_MOVIMIENTO
           AND TM.TITULO_ID(+) = 4
           AND CM.DESCRIPCION_ID(+) = M.CONCEPTO_MOV_ID
           AND M.CODIGO_EMPRESA = p_CodigoEmpresa
           AND (p_TipoMovimiento IS NULL OR M.TIPO_MOVIMIENTO = SUBSTR(p_TipoMovimiento, 1, 1))
           AND (p_FechaDesde IS NULL OR TRUNC(M.FECHA_MOVIMIENTO) >= TRUNC(p_FechaDesde))
           AND (p_FechaHasta IS NULL OR TRUNC(M.FECHA_MOVIMIENTO) <= TRUNC(p_FechaHasta))
           AND (NVL(p_CodigoIcp, 0) = 0 OR D.CODIGO_ICP = p_CodigoIcp)
         ORDER BY M.FECHA_MOVIMIENTO DESC, M.CODIGO_MOV_BIEN DESC;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/
