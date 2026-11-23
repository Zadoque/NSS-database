-- Os templates de convite e verificação precisam conter a ação também em texto plano.
UPDATE messaging.email_template_versions
SET status = 'RETIRED'
WHERE template_key IN ('INVITATION', 'VERIFY_EMAIL') AND status = 'ACTIVE';

INSERT INTO messaging.email_template_versions
    (template_key, version, subject_template, plain_text_template, html_template,
     status, content_sha256, activated_at)
VALUES
    ('INVITATION', 2, 'Convite para o NSS',
     E'Você recebeu um convite para {{organization}}. Tipo: {{invitationType}}. O link expira em 72 horas.\n\nAção: {{actionUrl}}',
     '<!doctype html><html lang="pt-BR"><body><main style="max-width:600px;margin:24px auto;padding:24px;font:16px Arial,sans-serif"><h1>Convite para o NSS</h1><p>Você recebeu um convite para {{organization}}.<br>Tipo: {{invitationType}}.<br>O link expira em 72 horas.</p><p><a href="{{actionUrl}}">Continuar no portal NSS</a></p><footer><p>Mensagem transacional do NSS/UENF. Não responda com senhas ou tokens.</p></footer></main></body></html>',
     'ACTIVE', 'f44c20b1213dd6619ac3083cefba465bb997bd7955e9d3046562686edd4854a7', now()),
    ('VERIFY_EMAIL', 2, 'Confirmação de e-mail da solicitação NSS',
     E'Confirme seu e-mail para encaminhar sua solicitação. O link expira em 24 horas. Protocolo: {{protocol}}.\n\nAção: {{actionUrl}}',
     '<!doctype html><html lang="pt-BR"><body><main style="max-width:600px;margin:24px auto;padding:24px;font:16px Arial,sans-serif"><h1>Confirmação de e-mail da solicitação NSS</h1><p>Confirme seu e-mail para encaminhar sua solicitação.<br>O link expira em 24 horas.<br>Protocolo: {{protocol}}.</p><p><a href="{{actionUrl}}">Continuar no portal NSS</a></p><footer><p>Mensagem transacional do NSS/UENF. Não responda com senhas ou tokens.</p></footer></main></body></html>',
     'ACTIVE', '4981ada33309b2e7174919ebcda05b8c3666f94570f52250ec90f72873c23274', now());
