/* See LICENSE file for copyright and license details. */
/* bootxnix: full config, copied over config.def.h at build time. Only the
   args[] block (plus vpn_ip) differs from upstream: vpn ip / cpu / ram / datetime. */

/* interval between updates (in ms) */
const unsigned int interval = 1000;

/* text to show if no value can be retrieved */
static const char unknown_str[] = "n/a";

/* maximum output string length */
#define MAXLEN 2048

/* VPN: IPv4 of whichever tunnel is up, __wg's wg first, then openvpn's tun0;
   n/a when neither. config.h is included by slstatus.c, so a local component
   can call the stock ipv4(). */
static const char *
vpn_ip(const char *unused)
{
	const char *ip;

	(void)unused;
	if ((ip = ipv4("wg")) || (ip = ipv4("tun0")))
		return ip;
	return NULL;
}

static const struct arg args[] = {
	/* function     format          argument */
	{ vpn_ip,       " vpn %s ",     NULL },
	{ cpu_perc,     "  %s%% cpu ",  NULL },
	{ ram_perc,     " %s%% ram ",   NULL },
	{ datetime,     " %s ",         "%d.%m.%Y %H:%M" },
};
