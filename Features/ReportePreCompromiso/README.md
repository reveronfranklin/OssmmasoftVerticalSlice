# Reporte de precompromiso R29

Implementación del RDF publicada en QA el 29/11/2026 para el Motor de Formularios. Ejecutor `REPORTE_PRECOMP_PDF`, alias `REP_PRECOMP`. La ficha de ADM_SOLICITUDES conserva su reporte actual, según decisión del usuario.

## Archivos

- `ReportePreCompromisoGetAll.cs`: modelos, fórmulas originales y handler de lectura; sin endpoint público alternativo.
- `SP_REP_PRECOMP_GET.sql`: cuatro cursores de cabecera, renglones, imputaciones y POAM.
- `ReportePreCompromisoPdf.cs`: generador QuestPDF, totales y firmas.
- `INSTALL_PRECOMP.sql`: verificación de la dependencia de metas e instalación del SP.
- `../MotorFormularios/Sql/24_MFO_SEMILLA_PRECOMP.sql`: formulario, publicación de versión, reporte y parámetros.

## Instalación cuando se resuelvan las dependencias

1. Confirmar acceso ADM a las tablas/funciones de cabecera, renglones e imputaciones. PRE_METAS no es requisito de esta entrega: el usuario autorizó omitir POAM provisionalmente con aviso visible en las solicitudes afectadas.
2. Desde SQL*Plus/SQLcl con permisos de instalación en ADM, ejecutar `@INSTALL_PRECOMP.sql`. Verifica que el SP quede VALID; revisar ALL_ERRORS ante un fallo.
3. Publicar el backend que contiene el registro del ejecutor.
4. Conectado como MFO ejecutar `@24_MFO_SEMILLA_PRECOMP.sql <codigo_empresa>`; la empresa es obligatoria. La segunda ejecución verifica el alias y no vuelve a crearlo. Un alias ocupado por otra empresa o una instalación incompatible produce error en lugar de sobrescribirla.
5. Conceder permisos de formulario y reporte en la administración MFO existente. No se siembran usuarios ni accesos universales.
6. Abrir el formulario desde Reportes o `/apps/mfo/reporte/REP_PRECOMP`, seleccionar presupuesto/número/firma y comprobar el PDF dentro del visor.

SP y semilla instalados en QA: SP VALID, formulario/reporte ID 61, cinco parámetros. Backend r29-precomp-20261129 activo; doce pruebas HTTP correctas. El frontend existente se reutiliza. Evidencia y retorno en Requerimientos/29 - ADM_PRE_COMPROMISOS/Despliegue/ del workspace MM. Aceptación funcional pendiente.

## Verificación reproducible

Desde la raíz MM:

```bash
dotnet build OssmmasoftVerticalSlice/OssmmasoftVerticalSlice.csproj --no-restore
bash OssmmasoftVerticalSlice/scripts/check-oracle-identifiers.sh OssmmasoftVerticalSlice/Features/ReportePreCompromiso
bash OssmmasoftVerticalSlice/scripts/check-oracle-identifiers.sh OssmmasoftVerticalSlice/Features/MotorFormularios/Sql/24_MFO_SEMILLA_PRECOMP.sql
dotnet run --project 'Requerimientos/29 - ADM_PRE_COMPROMISOS/Pruebas/Verificar.csproj' -- /private/tmp/r29-pdf
```

Las pruebas no abren Oracle: validan fórmulas, nulos, límites de validación previos a conexión, registro MFO y PDFs sintéticos. La verificación visual y de texto de PDF se ejecuta por separado según las instrucciones de Pruebas.

## Lectura y paridad

No se trasladan LimpiaCaracteres, LimpiaEnrer ni UpdateMontoEnLetras. La bitácora de ejecución del Motor sí utiliza su infraestructura normal; la ausencia de DML se refiere a tablas de negocio.

La consulta de estado falla ante varias descriptivas coincidentes, en lugar de escoger una y duplicar importes. Hay aislamiento por empresa/presupuesto en relaciones conocidas. PRE_METAS y su clave deben verificarse cuando se recupere la sección POAM. Mientras tanto, se devuelve su cursor vacío y se marca en cabecera si hay información omitida.

El PDF conserva los conceptos funcionales y las fórmulas confirmadas. La reproducción exacta de tamaño, orientación, anclas y visibilidad de cada campo requiere el PDF de Oracle Reports o sus propiedades exportadas. No se declara paridad visual por una extracción de cadenas del RDF.

## Retorno

Conservar backend y definición previos antes de instalar. Para retirar la entrada nueva, desactivar su reporte/formulario desde la administración MFO y recuperar la versión anterior del backend si hace falta. No borrar ejecuciones ni tablas compartidas. La ficha y su reporte legacy no fueron cambiados.

## Logo institucional

Encabezado actualizado en QA el 30/11/2026, version r29-logo-20261130: logoLeft.jpeg a 95 puntos de ancho y titulo centrado. El ejecutor pasa el ambiente para resolver Assets/Reports desde ContentRootPath, con respaldo en AppContext.BaseDirectory. Validado en todas las paginas de prueba.
