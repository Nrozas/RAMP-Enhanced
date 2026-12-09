# RAMP Enhanced: cambios respecto a RAMP original

**Desarrollo de Enhanced:** [Nrozas](https://github.com/Nrozas).

**Proyecto original:** [RAMP, de Tyron s.r.o.](https://github.com/Tyron-s-r-o/ramp).

**Repositorio comunitario:** [Nrozas/RAMP-Enhanced](https://github.com/Nrozas/RAMP-Enhanced).

RAMP Enhanced conserva la base de RAMP y añade mejoras para gestionar puertos, HTTPS, dominios locales y acceso por red. Es un fork comunitario independiente; no sustituye la autoría del proyecto original. Se mantiene su licencia MIT y el reconocimiento de las dependencias y sus licencias.

Para consultar el inventario completo y actualizado de mejoras, incluidos la carpeta personalizada de localhost y los idiomas, abre [Cambios completos de RAMP Enhanced](CAMBIOS-COMPLETOS-RAMP-ENHANCED.md). Este documento conserva los enlaces y datos de la publicación 1.1.11.

## Descargar la versión publicada

**Versión: 1.1.11 (16), experimental. Requisitos: macOS 27 o posterior y Apple Silicon (arm64).**

- [Página de la versión y sus notas](https://github.com/Nrozas/RAMP-Enhanced/releases/tag/v1.1.11-experimental).
- [Descargar RAMP Enhanced 1.1.11 (16) — ZIP](https://github.com/Nrozas/RAMP-Enhanced/releases/download/v1.1.11-experimental/RAMPEnhanced-1.1.11-build16-experimental-arm64.zip).
- [Checksum SHA-256 del ZIP](https://github.com/Nrozas/RAMP-Enhanced/releases/download/v1.1.11-experimental/RAMPEnhanced-1.1.11-build16-experimental-arm64.zip.sha256).
- [Todas las versiones](https://github.com/Nrozas/RAMP-Enhanced/releases).

Extrae el ZIP, cierra la copia anterior y mueve `RAMPEnhanced.app` a Aplicaciones. La aplicación no incluye los proyectos, las bases de datos ni las claves privadas del desarrollador. Los servicios se descargan por separado desde el manifiesto upstream de `getramp.net`; no están incluidos en el ZIP de la app.

## Mejoras de Enhanced

| Área | Cambios respecto a la base original |
|---|---|
| Perfiles de puertos | Selector estándar, alternativos y personalizados. Estándar: HTTP 80, HTTPS 443, MySQL 3306 y Redis 6379. Alternativos: HTTP 8080, HTTPS 8443, MySQL 13306 y Redis 16379. |
| HTTPS integrado en el perfil | Los cuatro puertos se validan y guardan juntos. HTTPS se adapta al perfil elegido; en Personalizados se edita junto a los demás puertos. No requiere un segundo guardado de su puerto. |
| Conflictos y servicios | Comprobación de puertos, avisos de conflictos y reinicio del servicio cuya escucha cambia. Una modificación sin cambios en otros servicios no obliga a reiniciar toda la pila. |
| Carpeta localhost | Selección desde la interfaz, con traslado verificado y conservación del origen cuando se solicita copiar el contenido. Se exige detener los servicios antes de trasladar archivos. |
| Acceso LAN | Ajuste general y permiso por proyecto, detección de IP local y copia de URL. El acceso se limita a clientes locales y rangos privados; phpMyAdmin y Elasticvue permanecen locales. |
| HTTPS por vhost | Certificados para cada dominio y sus alias, firmados por una CA local. La confianza de esa CA se instala mediante una acción explícita. Los certificados se regeneran al cambiar nombres o cuando queda menos de un mes de vigencia, al preparar la configuración. |
| Dominios locales | Sincronización automática de altas, cambios y bajas en un bloque exclusivo `RAMP ENHANCED` de `/etc/hosts`, conservando el bloque del RAMP original. |
| Helper de permisos | Identidad propia de Enhanced y comprobación de firma entre app y helper. Permite autorización persistente cuando macOS aprueba el helper y la firma de equipo es válida; si no está disponible, utiliza autorización por operación. |
| Aislamiento | Datos y registros en carpetas `RAMPEnhanced`, separados del RAMP original. La integración compartida de terminal y el enlace global MySQL no se instalan automáticamente. |
| Importación desde RAMP | Herramienta de importación sin conexión para versiones idénticas de MySQL, con copia APFS, comparación SHA-256 y respaldo del estado anterior de Enhanced. Conserva las carpetas originales de los proyectos. |
| Interfaz e identidad | Icono del elefante con distintivo cian **E+**, botón compacto de enlace para copiar la URL y apertura en Finder del docroot exacto del vhost. «Acerca de» identifica a Nrozas y enlaza al repositorio, descargas y soporte de Enhanced, manteniendo el crédito original. |
| Actualizaciones | Las actualizaciones automáticas de la aplicación upstream están desactivadas para evitar sustituir Enhanced. Las versiones del fork se publican en GitHub Releases. |

## Qué significa «experimental»

La aplicación está en desarrollo y las descargas se publican como **prerelease**. La compilación utiliza una firma **Apple Development**: no tiene firma Developer ID de distribución ni notarización de Apple. Es independiente del certificado de la CA local usado por los vhosts HTTPS.

macOS puede bloquear la apertura o pedir una autorización en **Ajustes del Sistema → Privacidad y seguridad**. No se garantiza que esta compilación de desarrollo se ejecute en todos los Mac compatibles; la instalación en otro equipo y todas las combinaciones de proyectos, redes y navegadores no están completamente verificadas. No desactives Gatekeeper globalmente para instalarla. Si tu Mac la rechaza, puedes compilar el código con tu propio equipo en Xcode e informar del mensaje exacto en [Issues](https://github.com/Nrozas/RAMP-Enhanced/issues).

Publicar la app en GitHub no requiere pasar por la App Store. La notarización y una distribución Developer ID pueden añadirse más adelante, sin cambiar esa forma de descarga.

## Datos, migración y convivencia con RAMP

Conserva una copia de seguridad y el RAMP original mientras verificas tus proyectos. Las dos instalaciones mantienen datos separados: lo que cambies en una no se sincroniza con la otra. No ejecutes ambas usando los mismos puertos.

El importador `tools/migrate-ramp.py` muestra primero el plan sin modificar nada. Con `--apply`, exige detener ambos servidores, la misma versión exacta de MySQL y que Enhanced no tenga bases de datos de proyectos. Rechaza conflictos de dominios y conserva las bases/configuración anteriores de Enhanced para restaurarlas. No fusiona bases existentes ni migra automáticamente una bóveda de conexiones remotas. La copia APFS verificada no sustituye una copia de seguridad en otro disco.

Para acceder a un vhost desde otro equipo de la LAN, ese equipo debe resolver su dominio hacia la IP del servidor. Para HTTPS, además debe confiar en el certificado **público** de la CA local. Las claves privadas nunca se comparten ni se publican.

## Créditos y participación

RAMP Enhanced parte del código de RAMP; no reivindica como propias las funcionalidades heredadas de sus autores. Consulta [LICENSE](LICENSE) y [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md). Los errores, sugerencias y contribuciones pueden enviarse a [Issues](https://github.com/Nrozas/RAMP-Enhanced/issues) y mediante pull requests.
