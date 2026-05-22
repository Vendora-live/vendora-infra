# vendora-infra

Vendora production infrastructure — Docker Compose, nginx, Grafana provisioning.

## Dizin Yapısı

```
vendora-infra/
├── docker-compose.prod.yml   # Tüm servisleri ayağa kaldırır
├── nginx/
│   └── conf/
│       └── default.conf      # api.vendora.live + grafana.vendora.live
├── grafana/
│   └── provisioning/
│       ├── datasources/      # Loki auto-datasource
│       └── alerting/         # Contact points, routing, alert rules
└── .env                      # Gizli bilgiler — git'e girmez, elle oluştur
```

## İlk Kurulum (Sunucu)

```bash
git clone git@github.com:vendora-live/vendora-infra.git
cd vendora-infra
cp .env.example .env   # sonra değerleri doldur
```

### Certbot (ilk kez)

```bash
mkdir -p certbot/conf certbot/www uploads

# Sertifikaları al (önce nginx'i HTTP modunda başlat)
docker compose -f docker-compose.prod.yml up -d nginx
certbot certonly --webroot -w ./certbot/www -d api.vendora.live -d grafana.vendora.live
```

### Servisleri Başlat

```bash
# Loki ve Grafana'yı önce başlat (nginx grafana hostname'ini çözüyor)
docker compose -f docker-compose.prod.yml up -d loki grafana
docker compose -f docker-compose.prod.yml up -d
```

## Güncelleme (CI/CD otomatik yapar)

```bash
git pull origin main
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d --remove-orphans
```

## .env Değişkenleri

```env
DB_USERNAME=
DB_PASS=
JWT_SECRET=
MAIL_HOST=
MAIL_PORT=
MAIL_USERNAME=
MAIL_PASSWORD=
MAIL_API_KEY=
STRIPE_SECRET_KEY=
STRIPE_WEBHOOK_SECRET_KEY=
GOOGLE_CLIENT_ID=
GOOGLE_CLIENT_SECRET=
GITHUB_CLIENT_ID=
GITHUB_CLIENT_SECRET=
APP_CORS_ALLOWED_ORIGINS=
APP_FRONTEND_URL=
APP_BACKEND_URL=
COOKIE_DOMAIN=
REDIS_PASSWORD=
OPENAI_API_KEY=
GRAFANA_ADMIN_PASSWORD=
```

## Docker Image Paketleri

Sunucunun image çekebilmesi için ghcr.io paketlerinin **public** olması gerekir:

- `ghcr.io/vendora-live/vendora-backend`
- `ghcr.io/vendora-live/vendora-ai`

GitHub → Packages → Package settings → Change visibility → Public
