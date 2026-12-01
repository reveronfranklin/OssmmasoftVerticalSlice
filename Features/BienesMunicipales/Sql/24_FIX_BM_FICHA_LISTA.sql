-- R62. Paginar antes de enriquecer desde BM_V_BM1. Oracle 10g.
-- Respaldar SP_BM_BIEN_GET_ALL antes de instalar. No modifica datos.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF

CREATE OR REPLACE PROCEDURE BM.SP_BM_BIEN_GET_ALL (
    p_CodigoEmpresa IN NUMBER,
    p_SearchText IN VARCHAR2,
    p_Page IN NUMBER,
    p_PageSize IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_Page NUMBER := NVL(p_Page, 1);
    v_PageSize NUMBER := NVL(p_PageSize, 25);
    v_FromRow NUMBER;
    v_ToRow NUMBER;
BEGIN
    v_FromRow := ((v_Page - 1) * v_PageSize) + 1;
    v_ToRow := v_Page * v_PageSize;

    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_BIENES B,
           BM.BM_ARTICULOS A
     WHERE B.CODIGO_ARTICULO = A.CODIGO_ARTICULO
       AND B.CODIGO_EMPRESA = p_CodigoEmpresa
       AND (
            p_SearchText IS NULL
            OR TO_CHAR(B.CODIGO_BIEN) LIKE '%' || TRIM(p_SearchText) || '%'
            OR UPPER(B.NUMERO_PLACA) LIKE '%' || UPPER(p_SearchText) || '%'
            OR UPPER(A.DENOMINACION) LIKE '%' || UPPER(p_SearchText) || '%'
            OR UPPER(NVL(B.NUMERO_LOTE, '')) LIKE '%' || UPPER(p_SearchText) || '%'
       );

    OPEN p_ResultSet FOR
        WITH PAGINA AS (
            SELECT /*+ MATERIALIZE */ CODIGO_BIEN, RN
              FROM (
                  SELECT X.CODIGO_BIEN, ROWNUM RN
                    FROM (
                        SELECT B.CODIGO_BIEN
                          FROM BM.BM_BIENES B
                          JOIN BM.BM_ARTICULOS A ON A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
                         WHERE B.CODIGO_EMPRESA = p_CodigoEmpresa
               AND (p_SearchText IS NULL
                    OR TO_CHAR(B.CODIGO_BIEN) LIKE '%' || TRIM(p_SearchText) || '%'
                    OR UPPER(B.NUMERO_PLACA) LIKE '%' || UPPER(p_SearchText) || '%'
                    OR UPPER(A.DENOMINACION) LIKE '%' || UPPER(p_SearchText) || '%'
                    OR UPPER(NVL(B.NUMERO_LOTE, '')) LIKE '%' || UPPER(p_SearchText) || '%')
                         ORDER BY B.NUMERO_PLACA, B.CODIGO_BIEN
                    ) X
                   WHERE ROWNUM <= v_ToRow
              )
             WHERE RN >= v_FromRow
        )
        SELECT B.CODIGO_BIEN,
                               B.CODIGO_ARTICULO,
                               A.DENOMINACION ARTICULO,
                               B.NUMERO_PLACA,
                               B.NUMERO_LOTE,
                               NVL(B.VALOR_INICIAL, 0) VALOR_INICIAL,
                               NVL(B.VALOR_ACTUAL, B.VALOR_INICIAL) VALOR_ACTUAL,
                               B.FECHA_COMPRA,
                               B.FECHA_FACTURA,
                               B.NUMERO_FACTURA,
                               B.NUMERO_ORDEN_COMPRA,
                               NVL(B.CODIGO_PROVEEDOR, 0) CODIGO_PROVEEDOR,
                               NULL PROVEEDOR,
                               NVL(B.ORIGEN_ID, 0) ORIGEN_ID,
                               O.DESCRIPCION ORIGEN,
                               NVL(B.TIPO_IMPUESTO_ID, 0) TIPO_IMPUESTO_ID,
                               TI.DESCRIPCION TIPO_IMPUESTO,
                               NVL(V.ESPECIFICACION, BM.BM_ESPECIFICACIONES(B.CODIGO_BIEN)) ESPECIFICACION,
                               V.SERVICIO,
                               V.RESPONSABLE_BIEN,
                               V.UNIDAD_TRABAJO,
                               UPPER(B.CODIGO_BIEN || ' ' || B.NUMERO_PLACA || ' ' || A.DENOMINACION || ' ' || NVL(B.NUMERO_LOTE, '')) SEARCH_TEXT,
                               PG.RN
          FROM PAGINA PG
          JOIN BM.BM_BIENES B ON B.CODIGO_BIEN = PG.CODIGO_BIEN
                            AND B.CODIGO_EMPRESA = p_CodigoEmpresa
          JOIN BM.BM_ARTICULOS A ON A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
          LEFT JOIN BM.BM_DESCRIPTIVAS O ON O.DESCRIPCION_ID = B.ORIGEN_ID
          LEFT JOIN BM.BM_DESCRIPTIVAS TI ON TI.DESCRIPCION_ID = B.TIPO_IMPUESTO_ID
          LEFT JOIN (
              SELECT V.* FROM BM.BM_V_BM1 V
               WHERE V.CODIGO_EMPRESA = p_CodigoEmpresa
                 AND V.CODIGO_BIEN IN (SELECT CODIGO_BIEN FROM PAGINA)
          ) V ON V.CODIGO_BIEN = B.CODIGO_BIEN
         ORDER BY PG.RN;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR
            SELECT NULL CODIGO_BIEN,
                   NULL CODIGO_ARTICULO,
                   NULL ARTICULO,
                   NULL NUMERO_PLACA,
                   NULL NUMERO_LOTE,
                   NULL VALOR_INICIAL,
                   NULL VALOR_ACTUAL,
                   NULL FECHA_COMPRA,
                   NULL FECHA_FACTURA,
                   NULL NUMERO_FACTURA,
                   NULL NUMERO_ORDEN_COMPRA,
                   NULL CODIGO_PROVEEDOR,
                   NULL PROVEEDOR,
                   NULL ORIGEN_ID,
                   NULL ORIGEN,
                   NULL TIPO_IMPUESTO_ID,
                   NULL TIPO_IMPUESTO,
                   NULL ESPECIFICACION,
                   NULL SERVICIO,
                   NULL RESPONSABLE_BIEN,
                   NULL UNIDAD_TRABAJO,
                   NULL SEARCH_TEXT
              FROM DUAL
             WHERE 1 = 0;
END;
/

DECLARE
    v_errores NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_errores FROM USER_ERRORS
     WHERE NAME = 'SP_BM_BIEN_GET_ALL' AND TYPE = 'PROCEDURE';
    IF v_errores > 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Revisar USER_ERRORS: listado BM invalido');
    END IF;
END;
/
