# Contrato de mantenimiento manual CNT (R63)

Base `api/CntConciliacionManual`. Todos POST, JWT requerido. Respuesta `ResultDto<T>`: `data`, `isValid`, `message`, `page`, `totalPage`, `cantidadRegistros`. El controlador devuelve HTTP 200 para validaciones de negocio. La UI debe comprobar isValid. Empresa desde settings:EmpresaConfig, usuario autenticado validado contra UsuarioId. Consultas VIEW, guardados ADMIN de conciliacion existentes.

## Consultas

`Catalogos`: `{ "usuarioId": 1, "codigoCuentaBanco": 123, "buscar": "0001", "pagina": 1, "tamano": 30 }`. Tamano 1..100. Devuelve `{tiposTransaccion:[],tiposDocumento:[],documentos:[],totalDocumentos:0}`. Tipo: `{descripcionId,codigo,descripcion,columna,signo}`. Documento: `{codigoCheque,numeroDocumento,descripcion,monto,status,tipoCodigo,origen}`. `documentos` integra movimientos reales del Libro de Banco (`origen:"LIBRO"`) y cheques (`origen:"CHEQUE"`, sin duplicar cheques ya presentes en el libro) de la misma empresa y cuenta. Paginacion corresponde a documentos; tipos completos. Orden documentos fecha descendente, ID descendente. No convertir numero a entero.

`SaldoInicialSugerido`: `{ "usuarioId": 1, "codigoCuentaBanco": 123, "fechaDesde": "2026-09-01" }`. Devuelve `{saldoSugerido, origen, referencia, fechaReferencia}`. Busca primero `CNT_CONCILIACIONES.SALDO_BANCO` del periodo inmediatamente anterior (`origen:"CONCILIACION"`); si no existe o no fue poblado, usa `CNT_ESTADO_CUENTAS.SALDO_FINAL` del ultimo estado anterior de la cuenta (`origen:"ESTADO_ANTERIOR"`), o `origen:"NINGUNO"` con `saldoSugerido:null`. El usuario siempre puede ajustar el valor antes de guardar.

`Capacidades`: `{ "usuarioId":1,"clase":"E","codigoMaestro":123,"codigoDetalle":0 }`. Clase E estado, L libro. Para maestro nuevo admite `codigoCuentaBanco,fechaDesde,fechaHasta`. Devuelve `{puedeEditarMaestro,puedeInsertarDetalle,puedeEditarDetalle,motivoMaestro,motivoDetalle}`. Capacidad informativa; se revalida dentro de cada guardado. Un detalle debe pertenecer al maestro.

## Guardados

`GuardarEstado`: `{ "usuarioId":1,"codigoEstadoCuenta":0,"codigoCuentaBanco":123,"numeroEstadoCuenta":"DIC-2026","fechaDesde":"2026-12-01","fechaHasta":"2026-12-31","saldoInicial":100,"saldoFinal":125.50,"claveOperacion":"uuid-estable-por-formulario" }`.

`GuardarDetalle`: `{ "usuarioId":1,"codigoDetalleEdoCta":0,"codigoEstadoCuenta":123,"tipoTransaccionId":73,"numeroTransaccion":"COMISION-001","fechaTransaccion":"2026-12-02","descripcion":"Comision bancaria","monto":10.25,"codigoCheque":null,"claveOperacion":"uuid-estable-por-formulario" }`.

`GuardarLibro`: `{ "usuarioId":1,"codigoDetalleLibro":0,"codigoLibro":0,"codigoCuentaBanco":123,"fechaLibro":"2026-12-02","tipoDocumentoId":77,"numeroDocumento":"COMISION-001","descripcion":"Comision bancaria","monto":10.25,"codigoCheque":null,"claveOperacion":"uuid-estable-por-formulario" }`.

ID 0 crea; positivo actualiza. GuardarLibro crea o reutiliza libro por cuenta/dia; CodigoLibro opcional 0 al insertar desde cabecera. Devuelven `{codigo,codigoMaestro}` para refrescar seleccion. Numeros maximo20, descripcion1000, clave requerida al crear maximo64, fechas ISO. Dinero requerido, maximo absoluto9e12, hasta2 decimales. Revision 08/12/2026: `SaldoInicial` se sugiere desde el periodo anterior (editable); `SaldoFinal` se recalcula progresivamente en Oracle (`SALDO_INICIAL + SUM(MONTO)`) al insertar o actualizar movimientos en `GuardarDetalle`, y tambien al editar un maestro en `GuardarEstado` que ya posee movimientos.

Al seleccionar cheque enviar CodigoCheque y su numero exacto; se valida misma empresa/cuenta. Referencia libre usa null. La seleccion completa descripcion/monto pero admite correccion. Signo de tipo se aplica en SQL una sola vez; la UI no debe invertirlo nuevamente. Estado inicial T para detalle bancario, A para libro. No se acepta status del cliente.

Bloqueos: precierre/cierre por cuenta-periodo, movimiento C, temporal/historico, IDs ajenos, fecha fuera del estado y duplicados. Ejemplo: `isValid:false, message:"La cuenta y periodo estan en precierre o conciliacion cerrada."`.

Despues de guardar invalidar estados, detalles, libros y capacidades. Impedir doble clic mientras guarda y conservar clave en reintentos. No reintentar automaticamente una escritura con clave nueva. Cambiar banco limpia cuenta/seleccion; cuentas de consulta/manual usa SoloConfiguradas=false; Generar mantiene requisitos contables anteriores. Detalle bancario orden cronologico real ascendente y desempate SQL por numero/ID.
