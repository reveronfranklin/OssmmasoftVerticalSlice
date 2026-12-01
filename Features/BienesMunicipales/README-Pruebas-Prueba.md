# Pruebas en ambiente de prueba - Bienes Municipales

## Objetivo

Validar el modulo BM publicado contra Oracle de prueba, separando fallas de:

- Menu SIS.
- Conexion `DefaultConnectionBM`.
- Conexion `DefaultConnectionBMC`.
- Grants/permisos de objetos BM, BMC y PRE.
- Endpoints y pantallas frontend.

## Orden recomendado

1. Instalar/actualizar objetos SQL de la feature:
   - `Sql/00_INSTALL_BM_ENT1.sql`
   - `Sql/01_INSTALL_BM_ENT2.sql`
   - `Sql/02_INSTALL_BM_ENT3.sql`
   - `Sql/03_INSTALL_BM_ENT4.sql`
   - `Sql/04_INSTALL_BM_ENT5.sql`
   - `Sql/05_INSTALL_BM_ENT6.sql`
   - `Sql/09_INSTALL_BM_ENT7.sql`
   - `Sql/10_INSTALL_BM_ENT8.sql`
2. Instalar/actualizar menu:
   - `Sql/06_SEED_BM_MENU.sql`
3. Ejecutar grants runtime si el usuario de conexion no es el owner:
   - `Sql/08_GRANT_BM_RUNTIME.sql`
4. Validar objetos/grants/menu desde los usuarios de conexion:
   - `Sql/07_VAL_BM_GRANTS.sql`
5. Publicar backend y configurar:
   - `ConnectionStrings:DefaultConnectionBM`
   - `ConnectionStrings:DefaultConnectionBMC`
   - `settings:EmpresaConfig`
   - `settings:BmFiles`
6. Ejecutar smoke tests HTTP:
   - `BmSmokeTests.http`
7. Probar pantallas frontend desde el menu.

## Lectura rapida de fallas

- Si fallan `Bm1`, `BmBienes`, `BmUbicaciones`, `BmMovBienes`, `BmReportes/Placa` o `ReporteBm1`, revisar `DefaultConnectionBM`.
- Si fallan `BmConteo`, `BmConteoDetalle`, `BmConteoHistorico`, `BmReportes/ConteoDiferencias` o `BmReportes/ConteoHistorico`, revisar `DefaultConnectionBMC`.
- Si fallan `BmProcesosMasivos` o los reportes de lote/ficha/solicitudes/procesos masivos, validar que se haya ejecutado `Sql/09_INSTALL_BM_ENT7.sql` y `Sql/10_INSTALL_BM_ENT8.sql`.
- Si `BMC.BM_P_CONTEO` falla al abrir conteo, validar que BMC pueda leer `BMC.BM_V_BM1`.
- Si BM1 falla con error de paquete/funcion, validar `BM.BM_PKG_UTIL`.
- Si ubicaciones o BM1 fallan al resolver ICP, validar acceso a `PRE.PRE_INDICE_CAT_PRG`.
- Si el menu no aparece, validar `SIS.OSS_MENU`, `SIS.OSS_MENU_PERM`, `SIS.OSS_ROL_MENU` y que el usuario tenga rol `BM_MENU` o `BM_USUARIO`.

## Pantallas esperadas

- `/apps/Bm/Bm1`
- `/apps/Bm/BmContar`
- `/apps/Bm/BmConteo`
- `/apps/Bm/BmConteoDetalle`
- `/apps/Bm/BmConteoDetalleCompare`
- `/apps/Bm/BmConteoHistorico`
- `/apps/Bm/BmPlacasCuarentena`
- `/apps/Bm/ReporteBM1`
- `/apps/Bm/BmBienes`
- `/apps/Bm/BmCatalogos`
- `/apps/Bm/BmUbicaciones`
- `/apps/Bm/BmMovimientos`
- `/apps/Bm/BmProcesosMasivos`
- `/apps/Bm/BmReportes`

## Criterio minimo de aprobacion

- El menu muestra todas las opciones BM.
- `Bm1/GetListICP` responde `isValid = true`.
- `BmBienes/GetAll` responde `isValid = true`.
- `BmConteo/GetAll` responde `isValid = true`.
- Se puede abrir un conteo y el detalle se pobla desde `BMC.BM_V_BM1`.
- Se puede consultar diferencias e historico de conteos.
- Se puede previsualizar un proceso masivo y ver rechazos/errores por placa.
- Los reportes PDF se muestran en preview y Excel descarga archivo.

### Placa al crear conteos

Aplicar `Sql/20_FIX_BMC_CONTEO_PLACA.sql` en BMC para actualizar `BMC.BM_P_CONTEO`. El campo `BMC.BM_CONTEO_DETALLE.NUMERO_PLACA` se llena con `BMC.BM_V_BM1.NRO_PLACA` (placa completa), para coincidir con la placa recibida por `SP_BM_CONT_DET_REC`. La columna `NUMERO_PLACA` de la vista es una representacion abreviada o por rangos y no debe usarse como identificador al crear el detalle.

La correccion afecta nuevos conteos. Los detalles existentes conservan su valor anterior y requieren revisar los datos y posibles duplicados antes de corregirlos.

Verificacion en Oracle: crear un conteo, comprobar que la placa del detalle coincide con `NRO_PLACA` del bien y recibir esa placa en el mismo ICP y numero de conteo. Debe actualizar el detalle existente sin insertar otro registro.

## REQ 09: incorporaciones, movimientos y masivos

Actualizar BM con `Sql/21_FIX_BM_ING_MOV_MAS.sql` despues de los entregables
2, 5 y 7. Desplegar en conjunto las nuevas versiones backend/frontend.
Los scripts de instalacion originales tambien contienen las correcciones.
No ejecutar instalaciones antiguas despues de la actualizacion.

Pruebas funcionales pendientes en Oracle de prueba:

1. Incorporar dos bienes: comprobar placas distintas, lote comun, concepto
   de titulo 4/codigo 03 y usuario en bien/movimiento inicial.
2. Intentar placa/lote manual y concepto de otro titulo: rechazo sin inserciones.
3. Crear simultaneamente dos incorporaciones y un movimiento: sin IDs repetidos.
4. Aprobar simultaneamente la misma solicitud desde dos sesiones: un solo
   movimiento, una aprobacion exitosa y la otra rechazada como ya aprobada.
5. Registrar una fecha anterior: comprobar que el estado coincide con BM1
   por mayor codigo de movimiento.
6. Previsualizar masivo, cambiar filtros: ejecutar queda deshabilitado hasta
   consultar nuevamente. Agregar otro bien que coincida: no debe incluirse
   en la ejecucion del lote anterior.
7. Mover un bien despues del preview: ejecutar rechaza esa fila y conserva
   los exitos del resto. Volver a ejecutar el mismo snapshot no duplica traslados.
8. Provocar un error controlado por bien en el ambiente de prueba: comprobar
   rollback del movimiento de esa fila, detalle rechazado y totales correctos.
9. Validar lote grande, tiempos de espera por bloqueos y export de resultados.

### Resultado funcional QA - 2026-11-25

Ejecutadas 67 comprobaciones con datos controlados: todas aprobadas.
Se cubrieron altas por cantidad y concurrentes, placa/lote automaticos,
validaciones, edicion restringida, traslado, desincorporacion, reincorporacion,
historial con fechas anteriores, solicitud duplicada, doble aprobacion
simultanea y ejecucion parcial/completa de masivos.

Se indujo un error de auditoria para un solo bien temporal, despues de insertar
su movimiento: se comprobo que el savepoint elimina ese movimiento, conserva
el otro exitoso y registra el rechazo. El trigger temporal `BM_QA_R09_DET_ERR`
(17 caracteres) se retiro al finalizar. Los ocho bienes de la ultima ejecucion,
sus movimientos, solicitudes, trazas de insercion y procesos masivos se limpiaron
por identificadores y marcas exclusivos del ensayo.

La prueba descubrio consultas instaladas sin `NRO_PLACA`. Instalar tambien
`Sql/22_FIX_BM_MOV_LECTURAS.sql` despues del script 21: sincroniza los cursores
de `SP_BM_MOV_GET_BIEN`, `SP_BM_SOL_MOV_GET` y `SP_BM_PROC_MAS_PRE` con el backend.
El historial devuelve primero el mayor `CODIGO_MOV_BIEN`, usado por la ficha
para mostrar el estado actual. No es necesario republicar backend/frontend
para este complemento de consultas.

Evidencia reproducible en el workspace: `output/req09-pruebas/Functional.cs`
y `output/req09-pruebas/resultado.json`. Es un ejecutor QA con conexion y empresa
validadas; crea y retira exclusivamente fixtures marcados. La aceptacion del
usuario sigue correspondiendo a reglas, permisos y uso operativo del negocio.
