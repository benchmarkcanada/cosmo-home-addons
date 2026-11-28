# Cosmo Connect

Keeps an outbound, encrypted link from this Home Assistant to the Cosmo Home relay, so your home address works from anywhere without opening any ports (works behind Starlink and other carrier-grade NAT).

The HTTPS certificate and key stay on this Home Assistant (NGINX SSL proxy add-on). The relay only sees encrypted traffic and the hostname.

## Options

- **server**: relay control address
- **domain**: this home's public address
- **token**: the relay link token (secret; paste it yourself)
- **local_host / local_port**: where HTTPS is served inside Home Assistant (default: NGINX SSL proxy add-on, port 443)
