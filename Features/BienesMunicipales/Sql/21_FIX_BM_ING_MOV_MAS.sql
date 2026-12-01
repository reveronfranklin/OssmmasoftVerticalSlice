-- REQ 09: instalar como BM despues de entregables 2, 5 y 7.
-- Desplegar junto con backend/frontend actualizados. Sin cambios de datos.
-- Identificadores nuevos: BM_ITEM (7). Bloqueos exclusivos durante escritura
-- para interoperar con los escritores legacy MAX+1. Ejecutar en baja actividad.
SET DEFINE OFF;
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK;

CREATE OR REPLACE FUNCTION BM.NUMBER_PLACA (
    P_ART_CODE IN NUMBER,
    P_CODIGO_EMPRESA IN NUMBER
) RETURN VARCHAR2
IS
    V_PLACA VARCHAR2(20);
    V_NUMBER_NEXT VARCHAR2(10);
BEGIN
    SELECT TO_CHAR(NVL(MAX(TO_NUMBER(SUBSTR(NUMERO_PLACA, -5))), 0) + 1, 'FM00000')
      INTO V_NUMBER_NEXT
      FROM BM.BM_BIENES
     WHERE REGEXP_LIKE(NUMERO_PLACA, '-[0-9]{5}$');

    IF LENGTH(V_NUMBER_NEXT) <> 5 OR INSTR(V_NUMBER_NEXT, '#') > 0 THEN
        RETURN NULL;
    END IF;

    BEGIN
        SELECT A.CODIGO_GRUPO || '-' || A.CODIGO_NIVEL1 || '-' ||
               A.CODIGO_NIVEL2 || '-' || V_NUMBER_NEXT
          INTO V_PLACA
          FROM BM.BM_CLASIFICACION_BIENES A,
               BM.BM_ARTICULOS B
         WHERE A.CODIGO_CLASIFICACION_BIEN = B.CODIGO_CLASIFICACION_BIEN
           AND B.CODIGO_ARTICULO = P_ART_CODE
           AND A.CODIGO_EMPRESA = P_CODIGO_EMPRESA;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END;

    RETURN V_PLACA;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_BIEN_INS (
    p_CodigoEmpresa IN NUMBER,
    p_CodigoBien IN NUMBER,
    p_CodigoArticulo IN NUMBER,
    p_CodigoProveedor IN NUMBER,
    p_CodigoOrdenCompra IN NUMBER,
    p_OrigenId IN NUMBER,
    p_FechaFabricacion IN DATE,
    p_NumeroOrdenCompra IN VARCHAR2,
    p_FechaCompra IN DATE,
    p_NumeroPlaca IN VARCHAR2,
    p_NumeroLote IN VARCHAR2,
    p_ValorInicial IN NUMBER,
    p_ValorActual IN NUMBER,
    p_NumeroFactura IN VARCHAR2,
    p_FechaFactura IN DATE,
    p_TipoImpuestoId IN NUMBER,
    p_UsuarioId IN NUMBER,
    p_Cantidad IN NUMBER,
    p_CodigoDirBien IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_CodigoBien NUMBER;
    v_Existe NUMBER;
    v_Cantidad NUMBER;
    v_Count NUMBER := 0;
    v_NumeroLote BM.BM_BIENES.NUMERO_LOTE%TYPE;
    v_NumeroPlaca BM.BM_BIENES.NUMERO_PLACA%TYPE;
    v_ConceptoMovId NUMBER;
    v_CodigoMovBien NUMBER;
    v_SessionId VARCHAR2(24);
BEGIN
    -- Orden comun para evitar colisiones con escritores legacy MAX + 1.
    LOCK TABLE BM.BM_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_MOV_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_SOL_MOV_BIENES IN EXCLUSIVE MODE;
    IF NVL(p_UsuarioId, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Debe indicar el usuario de la operacion.');
    END IF;
    IF p_NumeroPlaca IS NOT NULL OR p_NumeroLote IS NOT NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Placa y lote se generan automaticamente.');
    END IF;
    v_Cantidad := NVL(p_Cantidad, 0);
    IF v_Cantidad <= 0 THEN
        v_Cantidad := 1;
    END IF;

    IF NVL(p_CodigoDirBien, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe asignar una ubicacion inicial.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_DIR_BIEN
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_DIR_BIEN = p_CodigoDirBien;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La ubicacion inicial no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    BEGIN
        SELECT DESCRIPCION_ID
          INTO v_ConceptoMovId
          FROM BM.BM_DESCRIPTIVAS
         WHERE CODIGO_EMPRESA = p_CodigoEmpresa
           AND TITULO_ID = 4
           AND CODIGO = '03'
           AND ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_TotalRecords := 0;
            p_Message := 'No existe el concepto de insercion de bienes.';
            OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
            ROLLBACK;
        RETURN;
    END;

    IF p_NumeroLote IS NULL THEN
        SELECT TO_CHAR(NVL(MAX(TO_NUMBER(NUMERO_LOTE)), 0) + 1)
          INTO v_NumeroLote
          FROM BM.BM_BIENES
         WHERE CODIGO_EMPRESA = p_CodigoEmpresa;
    ELSE
        v_NumeroLote := p_NumeroLote;
    END IF;

    v_SessionId := SUBSTR(RAWTOHEX(SYS_GUID()), 1, 24);

    LOOP
        EXIT WHEN v_Count = v_Cantidad;

        IF v_Cantidad = 1 AND p_NumeroPlaca IS NOT NULL THEN
            v_NumeroPlaca := p_NumeroPlaca;
        ELSE
            v_NumeroPlaca := BM.NUMBER_PLACA(p_CodigoArticulo, p_CodigoEmpresa);
        END IF;

        IF v_NumeroPlaca IS NULL THEN
            ROLLBACK;
            p_TotalRecords := 0;
            p_Message := 'No se pudo generar el numero de placa.';
            OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
            ROLLBACK;
        RETURN;
        END IF;

        SELECT COUNT(1)
          INTO v_Existe
          FROM BM.BM_BIENES
         WHERE CODIGO_EMPRESA = p_CodigoEmpresa
           AND NUMERO_PLACA = v_NumeroPlaca;

        IF v_Existe > 0 THEN
            ROLLBACK;
            p_TotalRecords := 0;
            p_Message := 'La placa ya existe para la empresa.';
            OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
            ROLLBACK;
        RETURN;
        END IF;

        SELECT COUNT(1)
          INTO v_Existe
          FROM BM.BM_PLACAS_CUARENTENA
         WHERE CODIGO_EMPRESA = p_CodigoEmpresa
           AND NUMERO_PLACA = v_NumeroPlaca;

        IF v_Existe > 0 THEN
            ROLLBACK;
            p_TotalRecords := 0;
            p_Message := 'La placa se encuentra en cuarentena.';
            OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
            ROLLBACK;
        RETURN;
        END IF;

        IF NVL(p_CodigoBien, 0) > 0 AND v_Cantidad = 1 THEN
            v_CodigoBien := p_CodigoBien;
        ELSE
            SELECT NVL(MAX(CODIGO_BIEN), 0) + 1
              INTO v_CodigoBien
              FROM BM.BM_BIENES;
        END IF;

        SELECT NVL(MAX(CODIGO_MOV_BIEN), 0) + 1
          INTO v_CodigoMovBien
          FROM BM.BM_MOV_BIENES;

        INSERT INTO BM.BM_BIENES (
            CODIGO_BIEN,
            CODIGO_ARTICULO,
            CODIGO_PROVEEDOR,
            CODIGO_ORDEN_COMPRA,
            ORIGEN_ID,
            FECHA_FABRICACION,
            NUMERO_ORDEN_COMPRA,
            FECHA_COMPRA,
            NUMERO_PLACA,
            NUMERO_LOTE,
            VALOR_INICIAL,
            VALOR_ACTUAL,
            USUARIO_INS,
            FECHA_INS,
            CODIGO_EMPRESA,
            NUMERO_FACTURA,
            FECHA_FACTURA,
            TIPO_IMPUESTO_ID
        ) VALUES (
            v_CodigoBien,
            p_CodigoArticulo,
            p_CodigoProveedor,
            p_CodigoOrdenCompra,
            p_OrigenId,
            p_FechaFabricacion,
            p_NumeroOrdenCompra,
            p_FechaCompra,
            v_NumeroPlaca,
            v_NumeroLote,
            p_ValorInicial,
            p_ValorActual,
            p_UsuarioId,
            SYSDATE,
            p_CodigoEmpresa,
            p_NumeroFactura,
            p_FechaFactura,
            p_TipoImpuestoId
        );

        INSERT INTO BM.BM_MOV_BIENES (
            CODIGO_MOV_BIEN,
            CODIGO_BIEN,
            TIPO_MOVIMIENTO,
            FECHA_MOVIMIENTO,
            CODIGO_DIR_BIEN,
            USUARIO_INS,
            FECHA_INS,
            CODIGO_EMPRESA,
            CONCEPTO_MOV_ID
        ) VALUES (
            v_CodigoMovBien,
            v_CodigoBien,
            'I',
            TRUNC(SYSDATE),
            p_CodigoDirBien,
            p_UsuarioId,
            SYSDATE,
            p_CodigoEmpresa,
            v_ConceptoMovId
        );

        INSERT INTO BM.BM_TMP_INSERT_BIENES (
            CODIGO_BIEN,
            SESSION_ID
        ) VALUES (
            v_CodigoBien,
            v_SessionId
        );

        v_Count := v_Count + 1;
    END LOOP;

    COMMIT;

    SELECT COUNT(1)
      INTO p_TotalRecords
      FROM BM.BM_TMP_INSERT_BIENES
     WHERE SESSION_ID = v_SessionId;

    OPEN p_ResultSet FOR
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
               UPPER(B.NUMERO_PLACA || ' ' || A.DENOMINACION || ' ' || NVL(B.NUMERO_LOTE, '')) SEARCH_TEXT
          FROM BM.BM_TMP_INSERT_BIENES T,
               BM.BM_BIENES B,
               BM.BM_ARTICULOS A,
               BM.BM_DESCRIPTIVAS O,
               BM.BM_DESCRIPTIVAS TI,
               BM.BM_V_BM1 V
         WHERE T.CODIGO_BIEN = B.CODIGO_BIEN
           AND B.CODIGO_ARTICULO = A.CODIGO_ARTICULO
           AND O.DESCRIPCION_ID(+) = B.ORIGEN_ID
           AND TI.DESCRIPCION_ID(+) = B.TIPO_IMPUESTO_ID
           AND V.CODIGO_BIEN(+) = B.CODIGO_BIEN
           AND T.SESSION_ID = v_SessionId
         ORDER BY B.NUMERO_PLACA;

    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_MOV_INS (
    p_UsuarioId IN NUMBER,
    p_CodigoEmpresa IN NUMBER,
    p_CodigoBien IN NUMBER,
    p_TipoMovimiento IN VARCHAR2,
    p_FechaMovimiento IN DATE,
    p_CodigoDirBien IN NUMBER,
    p_ConceptoMovId IN NUMBER,
    p_CodigoSolMovBien IN NUMBER,
    p_Extra1 IN VARCHAR2,
    p_Extra2 IN VARCHAR2,
    p_Extra3 IN VARCHAR2,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_Codigo NUMBER;
    v_Existe NUMBER;
    v_TipoUlt BM.BM_MOV_BIENES.TIPO_MOVIMIENTO%TYPE;
    v_Tipo VARCHAR2(1);
BEGIN
    -- Orden comun para evitar colisiones con escritores legacy MAX + 1.
    LOCK TABLE BM.BM_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_MOV_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_SOL_MOV_BIENES IN EXCLUSIVE MODE;
    IF NVL(p_UsuarioId, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Debe indicar el usuario de la operacion.');
    END IF;
    SELECT COUNT(1) INTO v_Existe
      FROM BM.BM_DESCRIPTIVAS
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa AND TITULO_ID = 4
       AND DESCRIPCION_ID = p_ConceptoMovId;
    IF v_Existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'El concepto no pertenece al catalogo de movimientos.');
    END IF;

    IF NVL(p_CodigoSolMovBien, 0) <> 0 THEN
        RAISE_APPLICATION_ERROR(-20005, 'Use Aprobar para generar movimientos desde solicitudes.');
    END IF;
    v_Tipo := UPPER(SUBSTR(p_TipoMovimiento, 1, 1));

    IF v_Tipo IS NULL OR v_Tipo NOT IN ('T', 'D', 'R') THEN
        p_TotalRecords := 0;
        p_Message := 'Tipo de movimiento no permitido.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF p_FechaMovimiento IS NULL THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar la fecha del movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(p_CodigoDirBien, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar la ubicacion.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(p_ConceptoMovId, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar el concepto del movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_BIEN = p_CodigoBien;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'El bien no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_DIR_BIEN
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_DIR_BIEN = p_CodigoDirBien;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La ubicacion no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    BEGIN
        SELECT TIPO_MOVIMIENTO
          INTO v_TipoUlt
          FROM (
                SELECT TIPO_MOVIMIENTO
                  FROM BM.BM_MOV_BIENES
                 WHERE CODIGO_EMPRESA = p_CodigoEmpresa
                   AND CODIGO_BIEN = p_CodigoBien
                 ORDER BY CODIGO_MOV_BIEN DESC
               )
         WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_TipoUlt := NULL;
    END;

    IF v_Tipo IN ('T', 'D') AND v_TipoUlt IN ('D', 'E') THEN
        p_TotalRecords := 0;
        p_Message := 'El bien tiene un movimiento final y no admite nuevos movimientos.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF v_Tipo = 'R' AND NVL(v_TipoUlt, ' ') NOT IN ('D', 'E') THEN
        p_TotalRecords := 0;
        p_Message := 'Solo se permite reincorporar bienes con ultimo movimiento final.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT NVL(MAX(CODIGO_MOV_BIEN), 0) + 1
      INTO v_Codigo
      FROM BM.BM_MOV_BIENES;

    INSERT INTO BM.BM_MOV_BIENES (
        CODIGO_MOV_BIEN,
        CODIGO_BIEN,
        TIPO_MOVIMIENTO,
        FECHA_MOVIMIENTO,
        CODIGO_DIR_BIEN,
        EXTRA1,
        EXTRA2,
        EXTRA3,
        USUARIO_INS,
        FECHA_INS,
        CODIGO_EMPRESA,
        CONCEPTO_MOV_ID,
        CODIGO_SOL_MOV_BIEN
    ) VALUES (
        v_Codigo,
        p_CodigoBien,
        v_Tipo,
        p_FechaMovimiento,
        p_CodigoDirBien,
        p_Extra1,
        p_Extra2,
        p_Extra3,
        p_UsuarioId,
        SYSDATE,
        p_CodigoEmpresa,
        p_ConceptoMovId,
        p_CodigoSolMovBien
    );

    COMMIT;

    BM.SP_BM_MOV_GET_BIEN(p_CodigoEmpresa, p_CodigoBien, p_ResultSet, p_Message, p_TotalRecords);
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_SOL_MOV_INS (
    p_CodigoEmpresa IN NUMBER,
    p_CodigoBien IN NUMBER,
    p_TipoMovimiento IN VARCHAR2,
    p_FechaMovimiento IN DATE,
    p_CodigoDirBien IN NUMBER,
    p_ConceptoMovId IN NUMBER,
    p_NumeroSolicitud IN VARCHAR2,
    p_UsuarioSolicita IN NUMBER,
    p_FechaIncidencia IN DATE,
    p_NotaIncidencia IN VARCHAR2,
    p_Extra1 IN VARCHAR2,
    p_Extra2 IN VARCHAR2,
    p_Extra3 IN VARCHAR2,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_CodigoSol NUMBER;
    v_CodigoMov NUMBER;
    v_Existe NUMBER;
    v_Tipo VARCHAR2(1);
    v_NumeroSolicitud VARCHAR2(50);
BEGIN
    -- Orden comun para evitar colisiones con escritores legacy MAX + 1.
    LOCK TABLE BM.BM_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_MOV_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_SOL_MOV_BIENES IN EXCLUSIVE MODE;
    IF NVL(p_UsuarioSolicita, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Debe indicar el usuario de la operacion.');
    END IF;
    SELECT COUNT(1) INTO v_Existe
      FROM BM.BM_DESCRIPTIVAS
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa AND TITULO_ID = 4
       AND DESCRIPCION_ID = p_ConceptoMovId;
    IF v_Existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'El concepto no pertenece al catalogo de movimientos.');
    END IF;

    v_Tipo := UPPER(SUBSTR(p_TipoMovimiento, 1, 1));

    IF NVL(p_CodigoBien, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar el bien.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF v_Tipo IS NULL OR v_Tipo NOT IN ('T', 'D', 'R') THEN
        p_TotalRecords := 0;
        p_Message := 'Tipo de movimiento no permitido para solicitud.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF p_FechaMovimiento IS NULL THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar la fecha del movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(p_CodigoDirBien, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar la ubicacion.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(p_ConceptoMovId, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar el concepto del movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_BIEN = p_CodigoBien;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'El bien no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_DIR_BIEN
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_DIR_BIEN = p_CodigoDirBien;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La ubicacion no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_SOL_MOV_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_BIEN = p_CodigoBien
       AND TIPO_MOVIMIENTO = v_Tipo
       AND NVL(APROBADO, 0) = 0;

    IF v_Existe > 0 THEN
        p_TotalRecords := 0;
        p_Message := 'Ya existe una solicitud pendiente para este bien y tipo de movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT NVL(MAX(CODIGO_SOL_MOV_BIEN), 0) + 1
      INTO v_CodigoSol
      FROM BM.BM_SOL_MOV_BIENES;

    SELECT NVL(MAX(CODIGO_MOV_BIEN), 0) + 1
      INTO v_CodigoMov
      FROM BM.BM_SOL_MOV_BIENES;

    v_NumeroSolicitud := NVL(TRIM(p_NumeroSolicitud), 'SOL-' || LPAD(v_CodigoSol, 8, '0'));

    INSERT INTO BM.BM_SOL_MOV_BIENES (
        CODIGO_MOV_BIEN,
        CODIGO_BIEN,
        TIPO_MOVIMIENTO,
        FECHA_MOVIMIENTO,
        CODIGO_DIR_BIEN,
        EXTRA1,
        EXTRA2,
        EXTRA3,
        FECHA_INS,
        CODIGO_EMPRESA,
        CONCEPTO_MOV_ID,
        CODIGO_SOL_MOV_BIEN,
        NUMERO_SOLICITUD,
        APROBADO,
        USUARIO_SOLICITA,
        FECHA_SOLICITA,
        FECHA_INCIDENCIA,
        NOTA_INCIDENCIA
    ) VALUES (
        v_CodigoMov,
        p_CodigoBien,
        v_Tipo,
        p_FechaMovimiento,
        p_CodigoDirBien,
        p_Extra1,
        p_Extra2,
        p_Extra3,
        SYSDATE,
        p_CodigoEmpresa,
        p_ConceptoMovId,
        v_CodigoSol,
        v_NumeroSolicitud,
        0,
        p_UsuarioSolicita,
        SYSDATE,
        p_FechaIncidencia,
        p_NotaIncidencia
    );

    COMMIT;

    OPEN p_ResultSet FOR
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
           AND S.CODIGO_SOL_MOV_BIEN = v_CodigoSol;

    p_TotalRecords := 1;
    p_Message := 'success';
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_SOL_MOV_APR (
    p_UsuarioId IN NUMBER,
    p_CodigoEmpresa IN NUMBER,
    p_CodigoSolMovBien IN NUMBER,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_CodigoMov NUMBER;
    v_Existe NUMBER;
    v_CodigoBien NUMBER;
    v_Tipo BM.BM_SOL_MOV_BIENES.TIPO_MOVIMIENTO%TYPE;
    v_Fecha DATE;
    v_Dir NUMBER;
    v_Concepto NUMBER;
    v_Extra1 VARCHAR2(100);
    v_Extra2 VARCHAR2(100);
    v_Extra3 VARCHAR2(100);
    v_TipoUlt BM.BM_MOV_BIENES.TIPO_MOVIMIENTO%TYPE;
BEGIN
    -- Orden comun para evitar colisiones con escritores legacy MAX + 1.
    LOCK TABLE BM.BM_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_MOV_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_SOL_MOV_BIENES IN EXCLUSIVE MODE;
    IF NVL(p_UsuarioId, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Debe indicar el usuario de la operacion.');
    END IF;
    SELECT CODIGO_BIEN, TIPO_MOVIMIENTO, FECHA_MOVIMIENTO, CODIGO_DIR_BIEN,
           CONCEPTO_MOV_ID, EXTRA1, EXTRA2, EXTRA3
      INTO v_CodigoBien, v_Tipo, v_Fecha, v_Dir, v_Concepto, v_Extra1, v_Extra2, v_Extra3
      FROM BM.BM_SOL_MOV_BIENES
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_SOL_MOV_BIEN = p_CodigoSolMovBien
       AND NVL(APROBADO, 0) = 0
       FOR UPDATE;

    SELECT COUNT(1) INTO v_Existe FROM BM.BM_DIR_BIEN
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa AND CODIGO_DIR_BIEN = v_Dir;
    IF v_Existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'La ubicacion de la solicitud no existe.');
    END IF;
    SELECT COUNT(1) INTO v_Existe FROM BM.BM_DESCRIPTIVAS
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa AND TITULO_ID = 4
       AND DESCRIPCION_ID = v_Concepto;
    IF v_Existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'El concepto no pertenece al catalogo de movimientos.');
    END IF;
    v_Tipo := UPPER(SUBSTR(v_Tipo, 1, 1));

    IF v_Tipo IS NULL OR v_Tipo NOT IN ('T', 'D', 'R') THEN
        p_TotalRecords := 0;
        p_Message := 'Tipo de movimiento no permitido para aprobacion.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF v_Fecha IS NULL THEN
        p_TotalRecords := 0;
        p_Message := 'La solicitud no tiene fecha de movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(v_Dir, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La solicitud no tiene ubicacion.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF NVL(v_Concepto, 0) = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La solicitud no tiene concepto de movimiento.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    BEGIN
        SELECT TIPO_MOVIMIENTO
          INTO v_TipoUlt
          FROM (
                SELECT TIPO_MOVIMIENTO
                  FROM BM.BM_MOV_BIENES
                 WHERE CODIGO_EMPRESA = p_CodigoEmpresa
                   AND CODIGO_BIEN = v_CodigoBien
                 ORDER BY CODIGO_MOV_BIEN DESC
               )
         WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_TipoUlt := NULL;
    END;

    IF v_Tipo IN ('T', 'D') AND v_TipoUlt IN ('D', 'E') THEN
        p_TotalRecords := 0;
        p_Message := 'El bien tiene un movimiento final y no admite nuevos movimientos.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    IF v_Tipo = 'R' AND NVL(v_TipoUlt, ' ') NOT IN ('D', 'E') THEN
        p_TotalRecords := 0;
        p_Message := 'Solo se permite reincorporar bienes con ultimo movimiento final.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT NVL(MAX(CODIGO_MOV_BIEN), 0) + 1
      INTO v_CodigoMov
      FROM BM.BM_MOV_BIENES;

    INSERT INTO BM.BM_MOV_BIENES (
        CODIGO_MOV_BIEN, CODIGO_BIEN, TIPO_MOVIMIENTO, FECHA_MOVIMIENTO,
        CODIGO_DIR_BIEN, EXTRA1, EXTRA2, EXTRA3, USUARIO_INS, FECHA_INS, CODIGO_EMPRESA,
        CONCEPTO_MOV_ID, CODIGO_SOL_MOV_BIEN
    ) VALUES (
        v_CodigoMov, v_CodigoBien, v_Tipo, v_Fecha,
        v_Dir, v_Extra1, v_Extra2, v_Extra3, p_UsuarioId, SYSDATE, p_CodigoEmpresa,
        v_Concepto, p_CodigoSolMovBien
    );

    UPDATE BM.BM_SOL_MOV_BIENES
       SET APROBADO = 1,
           USUARIO_UPD = p_UsuarioId,
           FECHA_UPD = SYSDATE,
           CODIGO_MOV_BIEN = v_CodigoMov
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_SOL_MOV_BIEN = p_CodigoSolMovBien;

    COMMIT;

    OPEN p_ResultSet FOR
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
           AND S.CODIGO_SOL_MOV_BIEN = p_CodigoSolMovBien;

    p_TotalRecords := 1;
    p_Message := 'success';
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        ROLLBACK;
        p_TotalRecords := 0;
        p_Message := 'Solicitud no encontrada o ya aprobada.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
    WHEN OTHERS THEN
        ROLLBACK;
        p_TotalRecords := 0;
        p_Message := 'Error tecnico: ' || SQLERRM;
        OPEN p_ResultSet FOR SELECT NULL CODIGO_SOL_MOV_BIEN FROM DUAL WHERE 1 = 0;
END;
/

CREATE OR REPLACE PROCEDURE BM.SP_BM_PROC_MAS_EJE (
    p_BienesCsv IN CLOB,
    p_CodigoEmpresa IN NUMBER,
    p_CodigoIcp IN NUMBER,
    p_CodigoDirOrigen IN NUMBER,
    p_CodigoArticulo IN NUMBER,
    p_PlacasCsv IN VARCHAR2,
    p_ResponsableText IN VARCHAR2,
    p_CodigoDirDestino IN NUMBER,
    p_ConceptoMovId IN NUMBER,
    p_FechaMovimiento IN DATE,
    p_UsuarioId IN NUMBER,
    p_Observacion IN VARCHAR2,
    p_ResultSet OUT SYS_REFCURSOR,
    p_Message OUT VARCHAR2,
    p_TotalRecords OUT NUMBER
) AS
    v_CodigoProc NUMBER;
    v_Error VARCHAR2(500);
    v_CodigoDet NUMBER;
    v_CodigoMov NUMBER;
    v_Existe NUMBER;
    v_Total NUMBER := 0;
    v_Exitos NUMBER := 0;
    v_Rechazos NUMBER := 0;
BEGIN
    -- Orden comun para evitar colisiones con escritores legacy MAX + 1.
    LOCK TABLE BM.BM_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_MOV_BIENES IN EXCLUSIVE MODE;
    LOCK TABLE BM.BM_SOL_MOV_BIENES IN EXCLUSIVE MODE;
    IF NVL(p_UsuarioId, 0) <= 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Debe indicar el usuario de la operacion.');
    END IF;
    SELECT COUNT(1) INTO v_Existe
      FROM BM.BM_DESCRIPTIVAS
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa AND TITULO_ID = 4
       AND DESCRIPCION_ID = p_ConceptoMovId;
    IF v_Existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'El concepto no pertenece al catalogo de movimientos.');
    END IF;

    IF TRIM(p_BienesCsv) IS NULL THEN
        RAISE_APPLICATION_ERROR(-20001, 'Debe previsualizar los bienes antes de ejecutar.');
    END IF;

    IF NVL(p_CodigoDirDestino, 0) = 0 OR NVL(p_ConceptoMovId, 0) = 0 OR p_FechaMovimiento IS NULL THEN
        p_TotalRecords := 0;
        p_Message := 'Debe indicar ubicacion destino, concepto y fecha.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_PROC_MASIVO FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT COUNT(1)
      INTO v_Existe
      FROM BM.BM_DIR_BIEN
     WHERE CODIGO_EMPRESA = p_CodigoEmpresa
       AND CODIGO_DIR_BIEN = p_CodigoDirDestino;

    IF v_Existe = 0 THEN
        p_TotalRecords := 0;
        p_Message := 'La ubicacion destino no existe.';
        OPEN p_ResultSet FOR SELECT NULL CODIGO_PROC_MASIVO FROM DUAL WHERE 1 = 0;
        ROLLBACK;
        RETURN;
    END IF;

    SELECT NVL(MAX(CODIGO_PROC_MASIVO), 0) + 1
      INTO v_CodigoProc
      FROM BM.BM_PROC_MASIVO;

    INSERT INTO BM.BM_PROC_MASIVO (
        CODIGO_PROC_MASIVO, CODIGO_EMPRESA, FECHA_PROC, TIPO_PROC,
        CODIGO_DIR_ORIGEN, CODIGO_ICP, CODIGO_ARTICULO, CODIGO_DIR_DESTINO,
        CONCEPTO_MOV_ID, FECHA_MOVIMIENTO, USUARIO_ID, OBSERVACION,
        TOTAL_PROCESADOS, TOTAL_EXITOSOS, TOTAL_RECHAZADOS, FECHA_INS
    ) VALUES (
        v_CodigoProc, p_CodigoEmpresa, SYSDATE, 'CAMBIO_DIRECCION',
        p_CodigoDirOrigen, p_CodigoIcp, p_CodigoArticulo, p_CodigoDirDestino,
        p_ConceptoMovId, p_FechaMovimiento, p_UsuarioId, p_Observacion,
        0, 0, 0, SYSDATE
    );

    -- Snapshot: codigoBien:codigoMovBien. No se agregan bienes nuevos por filtros.
    FOR r IN (
        SELECT B.CODIGO_BIEN, B.NUMERO_PLACA, V.NRO_PLACA, V.ARTICULO,
               V.CODIGO_DIR_BIEN CODIGO_DIR_ORIGEN,
               V.CODIGO_ICP CODIGO_ICP_ORIGEN, V.UNIDAD_TRABAJO UNIDAD_ORIGEN,
               V.CODIGO_MOV_BIEN
          FROM BM.BM_BIENES B
          LEFT JOIN BM.BM_V_BM1 V
            ON V.CODIGO_EMPRESA = B.CODIGO_EMPRESA AND V.CODIGO_BIEN = B.CODIGO_BIEN
         WHERE B.CODIGO_EMPRESA = p_CodigoEmpresa
           AND REGEXP_LIKE(',' || p_BienesCsv || ',', ',' || TO_CHAR(B.CODIGO_BIEN) || ':[0-9]+,')
         ORDER BY B.CODIGO_BIEN
    ) LOOP
        v_Total := v_Total + 1;
        SELECT NVL(MAX(CODIGO_PROC_MAS_DET), 0) + 1
          INTO v_CodigoDet
          FROM BM.BM_PROC_MAS_DET;

        SAVEPOINT BM_ITEM;
        BEGIN
        IF r.CODIGO_MOV_BIEN IS NULL OR
           INSTR(',' || p_BienesCsv || ',', ',' || TO_CHAR(r.CODIGO_BIEN) || ':' || TO_CHAR(r.CODIGO_MOV_BIEN) || ',') = 0 THEN
            RAISE_APPLICATION_ERROR(-20002, 'El bien cambio desde la previsualizacion. Consulte nuevamente.');
        END IF;
        IF r.CODIGO_DIR_ORIGEN = p_CodigoDirDestino THEN
            INSERT INTO BM.BM_PROC_MAS_DET (
                CODIGO_PROC_MAS_DET, CODIGO_PROC_MASIVO, CODIGO_EMPRESA,
                CODIGO_BIEN, NUMERO_PLACA, CODIGO_MOV_BIEN, ESTADO, MENSAJE, FECHA_INS
            ) VALUES (
                v_CodigoDet, v_CodigoProc, p_CodigoEmpresa,
                r.CODIGO_BIEN, r.NUMERO_PLACA, NULL, 'RECHAZADO',
                'El bien ya esta en la ubicacion destino.', SYSDATE
            );
            v_Rechazos := v_Rechazos + 1;
        ELSE
            SELECT NVL(MAX(CODIGO_MOV_BIEN), 0) + 1
              INTO v_CodigoMov
              FROM BM.BM_MOV_BIENES;

            INSERT INTO BM.BM_MOV_BIENES (
                CODIGO_MOV_BIEN, CODIGO_BIEN, TIPO_MOVIMIENTO, FECHA_MOVIMIENTO,
                CODIGO_DIR_BIEN, EXTRA1, EXTRA2, EXTRA3, USUARIO_INS, FECHA_INS,
                CODIGO_EMPRESA, CONCEPTO_MOV_ID, CODIGO_SOL_MOV_BIEN
            ) VALUES (
                v_CodigoMov, r.CODIGO_BIEN, 'T', p_FechaMovimiento,
                p_CodigoDirDestino, SUBSTR(p_Observacion, 1, 100),
                'PROC_MASIVO', TO_CHAR(v_CodigoProc), p_UsuarioId, SYSDATE,
                p_CodigoEmpresa, p_ConceptoMovId, NULL
            );

            INSERT INTO BM.BM_PROC_MAS_DET (
                CODIGO_PROC_MAS_DET, CODIGO_PROC_MASIVO, CODIGO_EMPRESA,
                CODIGO_BIEN, NUMERO_PLACA, CODIGO_MOV_BIEN, ESTADO, MENSAJE, FECHA_INS
            ) VALUES (
                v_CodigoDet, v_CodigoProc, p_CodigoEmpresa,
                r.CODIGO_BIEN, r.NUMERO_PLACA, v_CodigoMov, 'EXITOSO',
                'Movimiento generado.', SYSDATE
            );
            v_Exitos := v_Exitos + 1;
        END IF;
        EXCEPTION WHEN OTHERS THEN
            v_Error := SUBSTR(SQLERRM, 1, 500);
            ROLLBACK TO BM_ITEM;
            v_Rechazos := v_Rechazos + 1;
            INSERT INTO BM.BM_PROC_MAS_DET (
                CODIGO_PROC_MAS_DET, CODIGO_PROC_MASIVO, CODIGO_EMPRESA,
                CODIGO_BIEN, NUMERO_PLACA, ESTADO, MENSAJE, FECHA_INS
            ) VALUES (
                v_CodigoDet, v_CodigoProc, p_CodigoEmpresa,
                r.CODIGO_BIEN, r.NUMERO_PLACA, 'RECHAZADO', v_Error, SYSDATE
            );
        END;
    END LOOP;

    UPDATE BM.BM_PROC_MASIVO
       SET TOTAL_PROCESADOS = v_Total,
           TOTAL_EXITOSOS = v_Exitos,
           TOTAL_RECHAZADOS = v_Rechazos
     WHERE CODIGO_PROC_MASIVO = v_CodigoProc;

    COMMIT;

    p_TotalRecords := v_Total;
    p_Message := 'success';

    OPEN p_ResultSet FOR
        SELECT H.CODIGO_PROC_MASIVO,
               D.CODIGO_PROC_MAS_DET,
               D.CODIGO_BIEN,
               D.NUMERO_PLACA,
               NVL(B.NUMERO_PLACA, D.NUMERO_PLACA) NRO_PLACA,
               A.DENOMINACION ARTICULO,
               NVL(M0.CODIGO_DIR_BIEN, 0) CODIGO_DIR_ORIGEN,
               NVL(D0.CODIGO_ICP, 0) CODIGO_ICP_ORIGEN,
               NVL(P0.UNIDAD_EJECUTORA, P0.DENOMINACION) UNIDAD_ORIGEN,
               H.CODIGO_DIR_DESTINO,
               NVL(PD.UNIDAD_EJECUTORA, PD.DENOMINACION) UNIDAD_DESTINO,
               D.ESTADO,
               D.MENSAJE,
               NVL(D.CODIGO_MOV_BIEN, 0) CODIGO_MOV_BIEN,
               H.TOTAL_PROCESADOS,
               H.TOTAL_EXITOSOS,
               H.TOTAL_RECHAZADOS
          FROM BM.BM_PROC_MASIVO H
          JOIN BM.BM_PROC_MAS_DET D
            ON D.CODIGO_PROC_MASIVO = H.CODIGO_PROC_MASIVO
          LEFT JOIN BM.BM_BIENES B
            ON B.CODIGO_BIEN = D.CODIGO_BIEN
          LEFT JOIN BM.BM_ARTICULOS A
            ON A.CODIGO_ARTICULO = B.CODIGO_ARTICULO
          LEFT JOIN BM.BM_MOV_BIENES M0
            ON M0.CODIGO_EMPRESA = B.CODIGO_EMPRESA
           AND M0.CODIGO_BIEN = B.CODIGO_BIEN
           AND M0.CODIGO_MOV_BIEN <> NVL(D.CODIGO_MOV_BIEN, 0)
          LEFT JOIN BM.BM_MOV_BIENES M1
            ON M1.CODIGO_EMPRESA = B.CODIGO_EMPRESA
           AND M1.CODIGO_BIEN = B.CODIGO_BIEN
           AND M1.CODIGO_MOV_BIEN <> NVL(D.CODIGO_MOV_BIEN, 0)
           AND M1.CODIGO_MOV_BIEN > M0.CODIGO_MOV_BIEN
          LEFT JOIN BM.BM_DIR_BIEN D0
            ON D0.CODIGO_DIR_BIEN = M0.CODIGO_DIR_BIEN
          LEFT JOIN PRE.PRE_INDICE_CAT_PRG P0
            ON P0.CODIGO_ICP = D0.CODIGO_ICP
          LEFT JOIN BM.BM_DIR_BIEN DD
            ON DD.CODIGO_DIR_BIEN = H.CODIGO_DIR_DESTINO
          LEFT JOIN PRE.PRE_INDICE_CAT_PRG PD
            ON PD.CODIGO_ICP = DD.CODIGO_ICP
         WHERE H.CODIGO_PROC_MASIVO = v_CodigoProc
           AND M1.CODIGO_MOV_BIEN IS NULL
         ORDER BY D.CODIGO_PROC_MAS_DET;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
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
