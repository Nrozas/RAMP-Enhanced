# Cambios completos de RAMP Enhanced respecto a RAMP original

Desarrollo de Enhanced: [Nrozas](https://github.com/Nrozas). Proyecto de origen: [RAMP de Tyron s.r.o.](https://github.com/Tyron-s-r-o/ramp). Repositorio: [Nrozas/RAMP-Enhanced](https://github.com/Nrozas/RAMP-Enhanced).

Este documento reúne las mejoras del fork, las adaptaciones de funciones heredadas y las diferencias de distribución. No es solo una lista de novedades de la última release. RAMP Enhanced conserva las funciones de la base original —servicios, vhosts, herramientas de bases de datos y gestión de PHP— y no las presenta como desarrollo propio.

El código y la descarga de esta entrega corresponden a **1.1.16 (21)**.

## 1. Identidad, autoría e información

- Nombre y bundle de aplicación propios: `RAMPEnhanced.app` y `local.ramp.enhanced`.
- Icono del elefante violeta con distintivo cian **E+**, tanto en Icon Composer como en los tamaños de compatibilidad para Finder y Dock.
- «Acerca de» identifica el desarrollo de Nrozas, el repositorio, las descargas, las incidencias, el documento de diferencias y el estado experimental. Conserva el reconocimiento al RAMP original y a Tyron s.r.o.
- Versión y número de compilación actualizados en cada entrega para identificar qué app se está probando. La versión de la librería RAMPCore se muestra por separado.

## 2. Idiomas

- Opciones **Sistema, English, Español y Slovenčina**. El último es el eslovaco heredado de RAMP.
- «Sistema» elige el primer idioma compatible de las preferencias ordenadas de macOS. Si no encuentra ninguno, utiliza inglés en lugar del eslovaco de origen.
- La elección «Sistema» se conserva como tal y se vuelve a resolver al iniciar; no se confunde con una selección manual de inglés o español.
- Se conservan las elecciones explícitas de versiones anteriores. El cambio de idioma requiere reiniciar la aplicación.
- Catálogo de interfaz con traducciones en inglés y español, incluidos los ajustes de Enhanced y sus mensajes de estado. Los nombres de productos, comandos, rutas, dominios y los registros técnicos originales de los servicios no se traducen como si fueran texto normal.

## 3. Perfiles de puertos

- Selector de perfiles **Estándar, Alternativos y Personalizados**, disponible en la configuración.
- Estándar: HTTP **80**, HTTPS **443**, MySQL **3306** y Redis **6379**.
- Alternativos: HTTP **8080**, HTTPS **8443**, MySQL **13306** y Redis **16379**.
- En Personalizados se puede editar cada puerto. Se validan el rango, las duplicidades y los conflictos con otros procesos.
- Los cuatro puertos se guardan juntos. HTTPS se adapta al perfil elegido; no requiere editar y guardar otra vez su puerto en la zona HTTPS.
- El perfil y sus valores quedan guardados en `ramp.json`. Cambiar puertos no mueve los proyectos ni cambia las rutas de los directorios de datos.

## 4. Carpeta personalizada para localhost

- Se puede elegir una carpeta personalizada para localhost antes de instalar los servicios y cambiarla posteriormente desde Configuración.
- La carpeta seleccionada pasa a ser el document root del sitio localhost; no es necesario utilizar la ubicación predeterminada del RAMP original.
- Al cambiarla, se puede usar la carpeta elegida tal como está o copiar el contenido anterior a una carpeta nueva.
- La copia verifica el contenido, conserva el origen y actualiza las rutas de los vhosts que estaban dentro de la antigua carpeta localhost. Los proyectos externos a ella mantienen sus rutas.
- Para trasladar el contenido se exige detener los servicios y se indica que deben cerrarse también los editores que estén escribiendo. Las ubicaciones incompatibles se rechazan y una configuración rechazada por Apache se revierte.
- La operación no es un traslado de las bases de datos MySQL o Redis a la carpeta web.

- Enlace directo a localhost con icono de casa en la barra superior, antes de iniciar/detener servicios, que utiliza HTTP o HTTPS y el puerto configurado según el estado de HTTPS para localhost.
- Listado de archivos opcional para localhost y configurable de forma independiente en cada vhost, también por HTTPS. Se guarda desactivado por defecto. Con `index.php` o `index.html` se sirve la página; sin ellos muestra los archivos al activarlo y devuelve `Not Found` (HTTP 404) al desactivarlo. Oculta nombres que empiezan por punto y copias `*~` del listado; esto no sustituye los permisos de acceso a los archivos. Con LAN habilitada también se expone el listado a los clientes autorizados. Los proyectos pueden personalizar Apache mediante `.htaccess`.

## 5. Vhosts y acciones de proyecto

- Cada vhost puede activar HTTPS y autorizar o denegar su propio acceso por LAN.
- El botón de carpeta de Finder abre exactamente el docroot configurado. Evita subir por error hasta un repositorio superior por encontrar su `.git`.
- La apertura en PhpStorm conserva la búsqueda de la raíz del proyecto mediante sus metadatos.
- Acción **Copiar URL** con icono de enlace y texto de ayuda, alineada con los demás botones y sin ocupar dos líneas.
- Las URL utilizan el protocolo y el puerto configurados y omiten el puerto cuando corresponde al estándar HTTP 80 o HTTPS 443.

## 6. Acceso por LAN

- Zona propia de configuración y guardado independiente del ajuste LAN.
- Activación general y permiso adicional por vhost. El acceso se limita a clientes locales y rangos privados, incluidas las redes VPN privadas que pertenezcan a esos rangos.
- Detección de direcciones IPv4 activas, actualización de la lista y copia de la URL de acceso al sitio localhost por IP.
- phpMyAdmin y Elasticvue permanecen restringidos a clientes locales.
- Cada dispositivo cliente debe resolver el dominio del vhost hacia la IP del servidor mediante DNS o su archivo hosts. Abrir la IP por sí sola corresponde al sitio localhost y no sustituye al dominio de cada vhost.

## 7. HTTPS local

- HTTPS para localhost con interruptor y guardado independientes. Usa el puerto HTTPS del perfil y un certificado propio para `localhost`, emitido por la misma CA local. El icono de casa y los enlaces de herramientas locales usan HTTPS al activarlo; HTTP sigue disponible. No altera el HTTPS de los vhosts.

- El RAMP original excluía SSL en sus configuraciones generadas; Enhanced añade carga de módulos y configuración TLS en Apache cuando HTTPS está activo para localhost o algún vhost.
- Generación de una CA local privada y certificados para los nombres y alias de cada vhost.
- Las claves privadas se guardan fuera de los document roots, con permisos restringidos. No se incluyen en el repositorio ni en las descargas.
- Los certificados de vhost se regeneran al cambiar sus nombres o cuando queda menos de un mes de vigencia, al preparar la configuración. No es un servicio de renovación independiente ejecutándose continuamente.
- La CA no se reemplaza silenciosamente si está incompleta o necesita intervención. Instalar confianza es una acción explícita y distinta de generar certificados.
- Se puede confiar en la CA en el llavero del usuario del Mac y mostrar su certificado público para otros dispositivos. Cada cliente debe instalar su confianza por separado. Los certificados cubren los dominios, no la URL por IP.
- HTTP puede seguir disponible junto a HTTPS; activar HTTPS no configura por sí solo una redirección obligatoria desde HTTP.

## 8. Resolución de dominios y permisos

- Sincronización de altas, cambios y bajas de dominios locales, también tras renombrar un vhost.
- Bloque propio `RAMP ENHANCED` en `/etc/hosts`, preservando las entradas ajenas y el bloque de la instalación original de RAMP.
- Helper con identidad propia `local.ramp.enhanced.hostshelper`, independiente del helper original.
- La app y el helper comprueban mutuamente identificador y equipo de firma. El helper solo admite nombres validados y escribe en el archivo hosts fijo; no ofrece ejecución arbitraria de comandos.
- Autorización persistente cuando el helper está correctamente firmado y aprobado por macOS. Si no está disponible, los cambios recurren a autorización por operación. Una revocación de permisos o un cambio de firma pueden requerir una nueva aprobación.
- Si la sincronización falla o se cancela, se comunica el estado pendiente y se permite reintentar.

## 9. Servicios y puertos privilegiados

- El supervisor registra también las escuchas HTTPS y los cambios de acceso LAN de Apache.
- Un cambio de puertos o direcciones de escucha reinicia el servicio afectado; otros cambios mantienen su recarga gradual habitual cuando procede.
- Las comprobaciones informan de puertos ocupados y del proceso o PID cuando el sistema permite identificarlos.
- La aplicación no se ejecuta entera como administrador para utilizar puertos privilegiados. Se conserva la estrategia de escucha de Apache en macOS, junto con restricciones de acceso según la configuración local/LAN.
- La comprobación previa no reserva un puerto indefinidamente: si otro proceso lo ocupa después, el arranque puede fallar y debe revisarse el error.

## 10. Aislamiento y convivencia

- Datos, configuraciones, sockets y registros separados bajo las carpetas `RAMPEnhanced` de Application Support y Logs.
- Instalación y configuración inicial propias. No se importan automáticamente los datos del RAMP original al abrir Enhanced por primera vez.
- Protección contra seleccionar por error la instalación estándar original como perfil Enhanced mediante las variables de entorno habituales.
- Los comandos compartidos del terminal y el enlace global `/tmp/mysql.sock` no se instalan automáticamente en esta edición.
- Las dos aplicaciones pueden conservarse para comparar y volver atrás, pero no pueden utilizar simultáneamente los mismos puertos. Los cambios de datos entre ambas instalaciones no se sincronizan.

## 11. Importación desde RAMP original

- Herramienta `tools/migrate-ramp.py`, con informe previo sin cambios y aplicación explícita mediante `--apply`.
- Exige ambos servidores detenidos, la misma versión exacta de MySQL y que Enhanced no tenga bases de datos de proyectos que puedan sobrescribirse.
- Copia física sin conexión de MySQL y Redis mediante clon APFS, con comparación SHA-256 y conservación del estado anterior de Enhanced como respaldo.
- Importa los vhosts sin mover sus archivos, conserva los vhosts existentes de Enhanced, rechaza conflictos de dominios y mantiene la versión PHP que utilizaban los proyectos importados.
- Conserva la instalación original y proporciona instrucciones de restauración. No fusiona bases existentes ni migra automáticamente una bóveda de conexiones remotas.
- Es una herramienta de migración, no una actualización universal de MySQL ni una copia de seguridad independiente contra un fallo de disco. Los proyectos pueden contener rutas o credenciales explícitas que necesiten revisión.

## 12. Publicación, documentación y mantenimiento

- Repositorio propio, con conservación del historial de origen, licencia MIT y reconocimiento a los autores originales y dependencias.
- Releases experimentales en GitHub con ZIP, número real de versión/compilación, notas y checksum SHA-256.
- Herramienta de empaquetado que verifica la firma existente y rechaza datos de usuario y claves privadas dentro del bundle antes de generar la descarga.
- Documentación de compilación, publicación, comparación e importación. Herramienta para reproducir el distintivo E+ y sus tamaños de icono.
- Pruebas añadidas para perfiles, escuchas HTTPS/LAN, aislamiento de bloques hosts y del helper, selección de idioma, reinicios selectivos y migración con datos de prueba. Su existencia no implica que se ejecuten todas en cada entrega; las notas de cada versión indican las comprobaciones realizadas.
- Las actualizaciones automáticas de la aplicación original están desactivadas para no sustituir el fork. Los workflows heredados son manuales y requieren configurar sus runners y credenciales antes de utilizarlos.
- Los controles heredados de importación/desinstalación e integración compartida que no se han adaptado a la edición aislada no se presentan como herramientas habilitadas de Enhanced. La herramienta de importación desde RAMP es la indicada en la sección anterior.

## Versiones, descargas y estado experimental

- [Código fuente y documentación](https://github.com/Nrozas/RAMP-Enhanced).
- [Todas las versiones publicadas](https://github.com/Nrozas/RAMP-Enhanced/releases).
- [Descarga de esta entrega: 1.1.16 (21)](https://github.com/Nrozas/RAMP-Enhanced/releases/tag/v1.1.16-experimental).
- [Descargar el ZIP de 1.1.16 (21)](https://github.com/Nrozas/RAMP-Enhanced/releases/download/v1.1.16-experimental/RAMPEnhanced-1.1.16-build21-experimental-arm64.zip).
- [Comparación y detalles de esa publicación](CAMBIOS-RESPECTO-A-RAMP.md).

Las descargas actuales son para **Apple Silicon (arm64), macOS 27 o posterior**, y se publican como prerelease. Utilizan firma **Apple Development**, sin firma Developer ID de distribución ni notarización de Apple. macOS puede pedir autorización o impedir la ejecución en otro equipo; no se ha validado exhaustivamente la instalación y todas las combinaciones de proyectos, redes y navegadores. No se debe desactivar Gatekeeper globalmente para instalarlas. Puede compilarse el código con un equipo propio en Xcode.

La firma de distribución, la autorización del helper y la confianza de los certificados HTTPS son tres cuestiones distintas. Conservar el RAMP original y copias de seguridad permite probar Enhanced y volver atrás mientras se verifican los proyectos.
