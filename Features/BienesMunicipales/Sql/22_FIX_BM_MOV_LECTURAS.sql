-- REQ 09: sincronizar respuestas de movimientos/solicitudes/preview con backend.
-- Instalar despues de 21_FIX_BM_ING_MOV_MAS.sql. Sin cambios en datos.
-- No crea identificadores nuevos; nombres de 18, 17 y 18 caracteres.
SET DEFINE OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK;

CREATE OR REPLACE PROCEDURE BM.SP_BM_MOV_GET_BIEN (
    p_CodigoEmpresa IN NUMBER,
    p_CodigoBien IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
BEGIN
    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_MOV_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_BIEN = p_CodigoBien;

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
           AND M.CODIGO_BIEN = p_CodigoBien
         ORDER BY M.CODIGO_MOV_BIEN DESC;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_SOL_MOV_GET (
    p_CodigoEmpresa IN NUMBER,
    p_Aprobado IN NUMBER,
    p_SearchText IN VARCHAR2,
    p_TipoMovimiento IN VARCHAR2,
    p_FechaDesde IN DATE,
    p_FechaHasta IN DATE,
    p_CodigoDirBien IN NUMBER,
    p_Page IN NUMBER,
    p_PageSize IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_Page NUMBER := NVL(p_Page, 1);
    v_PageSize NUMBER := NVL(p_PageSize, 50);
    v_FromRow NUMBER;
    v_ToRow NUMBER;
BEGIN
    v_FromRow := ((v_Page - 1) * v_PageSize) + 1;
    v_ToRow := v_Page * v_PageSize;

    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_SOL_MOV_BIENES S,
           BM.BM_BIENES B,
           BM.BM_ARTICULOS A
     WHERE B.CODIGO_BIEN = S.CODIGO_BIEN
       AND A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
       AND S.CODIGO_EMPRESA = p_CodigoEmpresa
       AND (p_Aprobado < 0 OR NVL(S.APROBADO, 0) = p_Aprobado)
       AND (p_TipoMovimiento IS NULL OR S.TIPO_MOVIMIENTO = SUBSTR(p_TipoMovimiento, 1, 1))
       AND (p_FechaDesde IS NULL OR TRUNC(S.FECHA_MOVIMIENTO) >= TRUNC(p_FechaDesde))
       AND (p_FechaHasta IS NULL OR TRUNC(S.FECHA_MOVIMIENTO) <= TRUNC(p_FechaHasta))
       AND (NVL(p_CodigoDirBien, 0) = 0 OR S.CODIGO_DIR_BIEN = p_CodigoDirBien)
       AND (
            p_SearchText IS NULL
            OR UPPER(B.NUMERO_PLACA) LIKE '%' || UPPER(p_SearchText) || '%'
            OR UPPER(A.DENOMINACION) LIKE '%' || UPPER(p_SearchText) || '%'
            OR UPPER(NVL(S.NUMERO_SOLICITUD, '')) LIKE '%' || UPPER(p_SearchText) || '%'
       );

    OPEN p_ResultSet FOR
        SELECT *
          FROM (
                SELECT X.*, ROWNUM RN
                  FROM (
                        SELECT S.CODIGO_SOL_MOV_BIEN,
                               S.CODIGO_BIEN,
                               B.NUMERO_PLACA,
                               B.NUMERO_PLACA NRO_PLACA,
                               A.DENOMINACION ARTICULO,
                               S.TIPO_MOVIMIENTO,
                               TM.DESCRIPCION TIPO_MOVIMIENTO_DESC,
                               S.FECHA_MOVIMIENTO,
                               S.CODIGO_DIR_BIEN,
                               NVL(D.CODIGO_ICP, 0) CODIGO_ICP,
                               NVL(P.UNIDAD_EJECUTORA, P.DENOMINACION) UNIDAD_EJECUTORA,
                               NVL(S.CONCEPTO_MOV_ID, 0) CONCEPTO_MOV_ID,
                               CM.DESCRIPCION CONCEPTO_MOVIMIENTO,
                               S.NUMERO_SOLICITUD,
                               NVL(S.APROBADO, 0) APROBADO,
                               NVL(S.USUARIO_SOLICITA, 0) USUARIO_SOLICITA,
                               S.FECHA_SOLICITA,
                               S.FECHA_INCIDENCIA,
                               S.NOTA_INCIDENCIA
                          FROM BM.BM_SOL_MOV_BIENES S,
                               BM.BM_BIENES B,
                               BM.BM_ARTICULOS A,
                               BM.BM_DIR_BIEN D,
                               PRE.PRE_INDICE_CAT_PRG P,
                               BM.BM_DESCRIPTIVAS TM,
                               BM.BM_DESCRIPTIVAS CM
                         WHERE B.CODIGO_BIEN = S.CODIGO_BIEN
                           AND A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
                           AND D.CODIGO_DIR_BIEN(+) = S.CODIGO_DIR_BIEN
                           AND P.CODIGO_ICP(+) = D.CODIGO_ICP
                           AND TM.CODIGO(+) = S.TIPO_MOVIMIENTO
                           AND TM.TITULO_ID(+) = 4
                           AND CM.DESCRIPCION_ID(+) = S.CONCEPTO_MOV_ID
                           AND S.CODIGO_EMPRESA = p_CodigoEmpresa
                           AND (p_Aprobado < 0 OR NVL(S.APROBADO, 0) = p_Aprobado)
                           AND (p_TipoMovimiento IS NULL OR S.TIPO_MOVIMIENTO = SUBSTR(p_TipoMovimiento, 1, 1))
                           AND (p_FechaDesde IS NULL OR TRUNC(S.FECHA_MOVIMIENTO) >= TRUNC(p_FechaDesde))
                           AND (p_FechaHasta IS NULL OR TRUNC(S.FECHA_MOVIMIENTO) <= TRUNC(p_FechaHasta))
                           AND (NVL(p_CodigoDirBien, 0) = 0 OR S.CODIGO_DIR_BIEN = p_CodigoDirBien)
                           AND (
                                p_SearchText IS NULL
                                OR UPPER(B.NUMERO_PLACA) LIKE '%' || UPPER(p_SearchText) || '%'
                                OR UPPER(A.DENOMINACION) LIKE '%' || UPPER(p_SearchText) || '%'
                                OR UPPER(NVL(S.NUMERO_SOLICITUD, '')) LIKE '%' || UPPER(p_SearchText) || '%'
                           )
                         ORDER BY S.FECHA_SOLICITA DESC, S.CODIGO_SOL_MOV_BIEN DESC
                       ) X
                 WHERE ROWNUM <= v_ToRow
               )
         WHERE RN >= v_FromRow;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_PROC_MAS_PRE (
    p_CodigoEmpresa IN NUMBER,
    p_CodigoIcp IN NUMBER,
    p_CodigoDirOrigen IN NUMBER,
    p_CodigoArticulo IN NUMBER,
    p_PlacasCsv IN VARCHAR2,
    p_ResponsableText IN VARCHAR2,
    p_CodigoDirDestino IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
BEGIN
    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM (
            SELECT V.CODIGO_BIEN
              FROM BM.BM_V_BM1 V
              JOIN BM.BM_BIENES B
                ON B.CODIGO_BIEN = V.CODIGO_BIEN
               AND B.CODIGO_EMPRESA = V.CODIGO_EMPRESA
             WHERE V.CODIGO_EMPRESA = p_CodigoEmpresa
               AND (NVL(p_CodigoIcp, 0) = 0 OR V.CODIGO_ICP = p_CodigoIcp)
               AND (NVL(p_CodigoDirOrigen, 0) = 0 OR V.CODIGO_DIR_BIEN = p_CodigoDirOrigen)
               AND (NVL(p_CodigoArticulo, 0) = 0 OR B.CODIGO_ARTICULO = p_CodigoArticulo)
               AND (
                    TRIM(p_PlacasCsv) IS NULL
                    OR INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(V.NUMERO_PLACA)) || ',') > 0
                    OR INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(V.NRO_PLACA)) || ',') > 0
                    OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                             ',' || REPLACE(REPLACE(UPPER(TRIM(V.NUMERO_PLACA)), '-', ''), ' ', '') || ',') > 0
                    OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                             ',' || REPLACE(REPLACE(UPPER(TRIM(V.NRO_PLACA)), '-', ''), ' ', '') || ',') > 0
               )
               AND (TRIM(p_ResponsableText) IS NULL OR UPPER(NVL(V.RESPONSABLE_BIEN, '')) LIKE '%' || UPPER(p_ResponsableText) || '%')
            UNION ALL
            SELECT B.CODIGO_BIEN
              FROM BM.BM_BIENES B
              LEFT JOIN BM.BM_V_BM1 V
                ON V.CODIGO_EMPRESA = B.CODIGO_EMPRESA
               AND V.CODIGO_BIEN = B.CODIGO_BIEN
             WHERE B.CODIGO_EMPRESA = p_CodigoEmpresa
               AND TRIM(p_PlacasCsv) IS NOT NULL
               AND (
                    INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(B.NUMERO_PLACA)) || ',') > 0
                    OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                             ',' || REPLACE(REPLACE(UPPER(TRIM(B.NUMERO_PLACA)), '-', ''), ' ', '') || ',') > 0
               )
               AND NOT (
                    V.CODIGO_BIEN IS NOT NULL
                    AND (NVL(p_CodigoIcp, 0) = 0 OR V.CODIGO_ICP = p_CodigoIcp)
                    AND (NVL(p_CodigoDirOrigen, 0) = 0 OR V.CODIGO_DIR_BIEN = p_CodigoDirOrigen)
                    AND (NVL(p_CodigoArticulo, 0) = 0 OR B.CODIGO_ARTICULO = p_CodigoArticulo)
                    AND (TRIM(p_ResponsableText) IS NULL OR UPPER(NVL(V.RESPONSABLE_BIEN, '')) LIKE '%' || UPPER(p_ResponsableText) || '%')
               )
           );

    OPEN p_ResultSet FOR
        SELECT 0 CODIGO_PROC_MASIVO,
               0 CODIGO_PROC_MAS_DET,
               V.CODIGO_BIEN,
               V.NUMERO_PLACA,
               V.NRO_PLACA,
               V.ARTICULO,
               V.CODIGO_DIR_BIEN CODIGO_DIR_ORIGEN,
               V.CODIGO_ICP CODIGO_ICP_ORIGEN,
               V.UNIDAD_TRABAJO UNIDAD_ORIGEN,
               p_CodigoDirDestino CODIGO_DIR_DESTINO,
               NVL(PD.UNIDAD_EJECUTORA, PD.DENOMINACION) UNIDAD_DESTINO,
               'PREVIEW' ESTADO,
               'Bien seleccionado para cambio masivo.' MENSAJE,
               V.CODIGO_MOV_BIEN,
               p_TotalRecords TOTAL_PROCESADOS,
               0 TOTAL_EXITOSOS,
               0 TOTAL_RECHAZADOS
          FROM BM.BM_V_BM1 V
          JOIN BM.BM_BIENES B
            ON B.CODIGO_BIEN = V.CODIGO_BIEN
           AND B.CODIGO_EMPRESA = V.CODIGO_EMPRESA
          LEFT JOIN BM.BM_DIR_BIEN DD
            ON DD.CODIGO_DIR_BIEN = p_CodigoDirDestino
          LEFT JOIN PRE.PRE_INDICE_CAT_PRG PD
            ON PD.CODIGO_ICP = DD.CODIGO_ICP
         WHERE V.CODIGO_EMPRESA = p_CodigoEmpresa
           AND (NVL(p_CodigoIcp, 0) = 0 OR V.CODIGO_ICP = p_CodigoIcp)
           AND (NVL(p_CodigoDirOrigen, 0) = 0 OR V.CODIGO_DIR_BIEN = p_CodigoDirOrigen)
           AND (NVL(p_CodigoArticulo, 0) = 0 OR B.CODIGO_ARTICULO = p_CodigoArticulo)
           AND (
                TRIM(p_PlacasCsv) IS NULL
                OR INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(V.NUMERO_PLACA)) || ',') > 0
                OR INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(V.NRO_PLACA)) || ',') > 0
                OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                         ',' || REPLACE(REPLACE(UPPER(TRIM(V.NUMERO_PLACA)), '-', ''), ' ', '') || ',') > 0
                OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                         ',' || REPLACE(REPLACE(UPPER(TRIM(V.NRO_PLACA)), '-', ''), ' ', '') || ',') > 0
           )
           AND (TRIM(p_ResponsableText) IS NULL OR UPPER(NVL(V.RESPONSABLE_BIEN, '')) LIKE '%' || UPPER(p_ResponsableText) || '%')
        UNION ALL
        SELECT 0 CODIGO_PROC_MASIVO,
               0 CODIGO_PROC_MAS_DET,
               B.CODIGO_BIEN,
               B.NUMERO_PLACA,
               NVL(V.NRO_PLACA, B.NUMERO_PLACA) NRO_PLACA,
               A.DENOMINACION ARTICULO,
               NVL(V.CODIGO_DIR_BIEN, 0) CODIGO_DIR_ORIGEN,
               NVL(V.CODIGO_ICP, 0) CODIGO_ICP_ORIGEN,
               V.UNIDAD_TRABAJO UNIDAD_ORIGEN,
               p_CodigoDirDestino CODIGO_DIR_DESTINO,
               NVL(PD.UNIDAD_EJECUTORA, PD.DENOMINACION) UNIDAD_DESTINO,
               'RECHAZADO' ESTADO,
               CASE
                   WHEN V.CODIGO_BIEN IS NULL THEN 'El bien no existe en BM_V_BM1 y no esta permitido para movimientos.'
                   WHEN NVL(p_CodigoIcp, 0) <> 0 AND NVL(V.CODIGO_ICP, 0) <> p_CodigoIcp THEN 'El bien no pertenece al ICP origen seleccionado.'
                   WHEN NVL(p_CodigoDirOrigen, 0) <> 0 AND NVL(V.CODIGO_DIR_BIEN, 0) <> p_CodigoDirOrigen THEN 'El bien no pertenece a la ubicacion origen seleccionada.'
                   WHEN NVL(p_CodigoArticulo, 0) <> 0 AND NVL(B.CODIGO_ARTICULO, 0) <> p_CodigoArticulo THEN 'El bien no pertenece al articulo seleccionado.'
                   WHEN TRIM(p_ResponsableText) IS NOT NULL AND UPPER(NVL(V.RESPONSABLE_BIEN, '')) NOT LIKE '%' || UPPER(p_ResponsableText) || '%' THEN 'El bien no coincide con el responsable indicado.'
                   ELSE 'El bien no cumple los filtros seleccionados.'
               END MENSAJE,
               0 CODIGO_MOV_BIEN,
               p_TotalRecords TOTAL_PROCESADOS,
               0 TOTAL_EXITOSOS,
               0 TOTAL_RECHAZADOS
          FROM BM.BM_BIENES B
          JOIN BM.BM_ARTICULOS A
            ON A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
          LEFT JOIN BM.BM_V_BM1 V
            ON V.CODIGO_EMPRESA = B.CODIGO_EMPRESA
           AND V.CODIGO_BIEN = B.CODIGO_BIEN
          LEFT JOIN BM.BM_DIR_BIEN DD
            ON DD.CODIGO_DIR_BIEN = p_CodigoDirDestino
          LEFT JOIN PRE.PRE_INDICE_CAT_PRG PD
            ON PD.CODIGO_ICP = DD.CODIGO_ICP
         WHERE B.CODIGO_EMPRESA = p_CodigoEmpresa
           AND TRIM(p_PlacasCsv) IS NOT NULL
           AND (
                INSTR(',' || UPPER(p_PlacasCsv) || ',', ',' || UPPER(TRIM(B.NUMERO_PLACA)) || ',') > 0
                OR INSTR(',' || REPLACE(REPLACE(UPPER(p_PlacasCsv), '-', ''), ' ', '') || ',',
                         ',' || REPLACE(REPLACE(UPPER(TRIM(B.NUMERO_PLACA)), '-', ''), ' ', '') || ',') > 0
           )
           AND NOT (
                V.CODIGO_BIEN IS NOT NULL
                AND (NVL(p_CodigoIcp, 0) = 0 OR V.CODIGO_ICP = p_CodigoIcp)
                AND (NVL(p_CodigoDirOrigen, 0) = 0 OR V.CODIGO_DIR_BIEN = p_CodigoDirOrigen)
                AND (NVL(p_CodigoArticulo, 0) = 0 OR B.CODIGO_ARTICULO = p_CodigoArticulo)
                AND (TRIM(p_ResponsableText) IS NULL OR UPPER(NVL(V.RESPONSABLE_BIEN, '')) LIKE '%' || UPPER(p_ResponsableText) || '%')
           )
         ORDER BY CODIGO_ICP_ORIGEN, NUMERO_PLACA;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR
            SELECT 0 CODIGO_PROC_MASIVO,
                   0 CODIGO_PROC_MAS_DET,
                   0 CODIGO_BIEN,
                   NULL NUMERO_PLACA,
                   NULL NRO_PLACA,
                   NULL ARTICULO,
                   0 CODIGO_DIR_ORIGEN,
                   0 CODIGO_ICP_ORIGEN,
                   NULL UNIDAD_ORIGEN,
                   0 CODIGO_DIR_DESTINO,
                   NULL UNIDAD_DESTINO,
                   NULL ESTADO,
                   NULL MENSAJE,
                   0 CODIGO_MOV_BIEN,
                   0 TOTAL_PROCESADOS,
                   0 TOTAL_EXITOSOS,
                   0 TOTAL_RECHAZADOS
              FROM DUAL
             WHERE 1 = 0;
END;
/
