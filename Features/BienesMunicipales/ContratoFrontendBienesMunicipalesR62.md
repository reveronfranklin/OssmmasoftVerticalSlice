# Contrato de correcciones de Ficha y Reportes BM

Requerimiento 62. Fecha: 01/12/2026.

## Ficha paginada

`POST /api/BmBienes/GetAll`

```json
{"searchText":"02261","page":1,"pageSize":25}
```

`page` comienza en 1; DataGrid comienza en 0. `pageSize` admite la seleccion de pantalla 25, 50 o 100. `data` contiene solo la pagina solicitada; `cantidadRegistros` es el total filtrado, no el largo de `data`. Se conserva `ResultDto` con `isValid`, `message`, `page`, `totalPage` y `cantidadRegistros`; este endpoint no calcula `totalPage` (permanece el valor legado 0). El frontend obtiene la navegacion del total y el tamano de pagina.

Consultar o Enter aplica el texto. Escribir no consulta automaticamente. Refrescar aplica el texto visible. Una consulta o cambio de pagina limpia la seleccion y el detalle; respuestas anteriores no pueden reemplazar el estado vigente. La pantalla conserva la placa como texto y permite seleccionarla para copiarla.

`SP_BM_BIEN_GET_ALL` pagina antes de enriquecer desde `BM_V_BM1`; mantiene los campos existentes y agrega orden estable por placa y codigo de bien. No cambia la busqueda parcial ni las reglas de movimiento final.

## Reportes por placa y ficha

Operaciones POST bajo `/api/BmReportes/`:

| Datos JSON | PDF | Excel |
| --- | --- | --- |
| `Placa` | `PlacaPdf` | `PlacaExcel` |
| `Ficha` | `FichaPdf` | `FichaExcel` |

Las seis operaciones reciben el mismo cuerpo:

```json
{"numeroPlaca":"2-01-00-00014","codigoIcp":0}
```

`numeroPlaca` es obligatorio y se recortan espacios exteriores sin modificar ceros ni guiones. `codigoIcp` es opcional, con 0 como todas las ubicaciones; valores negativos son invalidos. La empresa se obtiene de `settings:EmpresaConfig`.

Un ICP positivo restringe por la ubicacion vigente del bien, determinada por el mayor `CODIGO_MOV_BIEN` dentro de su empresa y bien, segun la convencion existente. En Ficha, una vez seleccionado el bien por placa e ICP, se incluyen sus secciones e historial completo; no se recortan movimientos historicos al ICP actual. Sin coincidencia no aparecen fotos sueltas de otra seleccion.

Respuesta JSON de datos:

```json
{"isValid":true,"message":"success","data":[],"page":0,"totalPage":0,"cantidadRegistros":0}
```

Se conservan los DTO de filas existentes: Placa devuelve datos del bien y ubicacion; Ficha devuelve seccion, referencia, descripcion, fecha, unidad y observacion. `cantidadRegistros` de Ficha representa bienes seleccionados, no cantidad de secciones. No son endpoints paginados.

Validacion de placa o ICP, sin abrir conexion:

```json
{"isValid":false,"message":"Indique el numero de placa completo.","data":null}
```

La consulta sin coincidencias sigue siendo valida con `data: []` y la pantalla muestra un mensaje. Los exports sin datos devuelven JSON `isValid: false` con mensaje de negocio en lugar de un archivo vacio. PDF con datos devuelve `application/pdf`; Excel con datos devuelve XLSX. Se conserva el visor PDF embebido. Cambiar filtros invalida el visor y la grilla anteriores; un archivo tardio no se muestra ni se descarga.

## Catalogo ICP

`GET /api/BmUbicaciones/GetIcp` conserva su contrato: `ResultDto` con `data: [{codigoIcp, unidadTrabajo}]`, limitado por la empresa configurada. La pantalla usa un selector con codigo y descripcion en Por placa, Ficha, Por ubicacion y Movimientos por filtro.

Por ubicacion conserva su resumen por direccion y exige seleccion de ICP en esta pantalla. No se convierte en un reporte nuevo de fichas multiples. Por placa y Ficha conservan la placa individual obligatoria y agregan ICP opcional. El cambio de modalidad reinicia el ICP.

## Instalacion

Instalar `Sql/23_FIX_BM_FICHA_REPORTES.sql` y `Sql/24_FIX_BM_FICHA_LISTA.sql` en BM antes del backend R62 y despues publicar frontend. Los parametros nuevos de los SP de reporte son entradas opcionales al final de la firma, preservando llamadas anteriores. No se cambia el esquema de tablas ni se modifica informacion de bienes.


## Catalogo especifico de Reportes BM

Desde frontend 1.2.58, Reportes BM utiliza `GET /api/BmReportes/Icp` en lugar del catalogo general de ubicaciones. No recibe empresa: se obtiene de configuracion. Devuelve `ResultDto<List<BmReporteIcpResponse>>` sin paginacion (`page` y `totalPage` en 0; `cantidadRegistros` es el numero de ICP de la empresa).

```json
{"isValid":true,"message":"success","data":[{"codigoIcp":2268,"ano":2025,"unidadTrabajo":"DIRECCION DECONTRATACIONES PUBLICAS","totalMovimientos":59,"bienesUbicados":41,"bienesVigentes":41}],"page":0,"totalPage":0,"cantidadRegistros":393}
```

La muestra ilustra una fila; el endpoint devuelve el catalogo completo de la empresa. `totalMovimientos` cuenta movimientos historicos asociados a direcciones del ICP; `bienesUbicados` cuenta bienes cuyo ultimo movimiento corresponde al ICP, incluidos D/E; `bienesVigentes` excluye D/E. Los contadores son generales, no se recalculan con las fechas o tipo de movimiento elegidos en la pantalla.

Orden: mayor cantidad de movimientos primero, despues ano descendente, descripcion y codigo. El frontend conserva esa prioridad, con desempate alfabetico en espanol. No se agrupan ICP por nombre ni se reemplazan codigos de otros ejercicios.

La pantalla aplica por defecto:

| Modalidad | ICP ofrecidos |
| --- | --- |
| Por ubicacion | `bienesVigentes > 0` |
| Movimientos por filtro | `totalMovimientos > 0`, incluidos historicos |
| Por placa y Ficha | `bienesUbicados > 0`, sin ocultar bienes cuyo movimiento final sea D/E |

`Incluir ICP sin datos` permite ver todo el catalogo, manteniendo los ICP con movimientos primero. Al ocultar los ICP sin datos se limpia cualquier seleccion que deje de ser aplicable. Cada opcion muestra codigo, ano y descripcion, mas cantidad de movimientos y bienes vigentes.

`GET /api/BmUbicaciones/GetIcp` conserva su contrato y universo para otros procesos. Instalar `25_BM_REP_ICP_LST.sql` en BM antes del backend con esta nueva ruta. En QA el usuario de conexion es BM; si otro ambiente usa un usuario runtime distinto, otorgar EXECUTE del SP a ese usuario siguiendo los grants existentes.

Por ubicacion ahora devuelve un resultado JSON invalido con mensaje de negocio en PDF/Excel cuando no hay bienes vigentes, en vez de exportar una hoja vacia; la consulta JSON conserva su respuesta valida con lista vacia o contadores cero.


Para mantener el contrato de movimientos, `26_BM_REP_MOV_PLACA.sql` agrega NRO_PLACA (valor de NUMERO_PLACA) a los cursores de SP_BM_REP_MOV_BIEN y SP_BM_REP_MOV_FILT. Evita ORA-50033 en los endpoints de datos, PDF y Excel que reutilizan BmMovimientoResponse; no modifica filtros ni registros.
