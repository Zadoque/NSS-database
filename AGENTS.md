# Regras de execução do NSS

- Trabalhe na etapa aprovada em ambiente isolado. Preserve alterações existentes e não troque o ambiente ativo sem aprovação explícita.
- Registre critérios de aceite antes de alterar comportamento. Mudanças em contratos de schema, autenticação ou interpretação epidemiológica exigem aprovação.
- Use revisão independente de QA em modo de leitura. Para metas de desempenho, solicite revisão independente da comparação e da evidência.
- Rode as verificações relevantes ao diff. Use PostgreSQL e Redis reais para os contratos críticos e testes de mutação dirigidos quando aplicáveis. Verificações não executadas ficam pendentes.
- Compare alternativas no mesmo snapshot e nas mesmas condições. Confirme paridade antes de medir desempenho.
- Registre no PR os comandos, resultados, achados e limitações. As verificações obrigatórias devem passar na revisão integrada. Não reduza critérios para contornar falhas.

## Banco de dados

Este repositório define o schema, papéis, permissões e seeds da versão inicial. Use apenas fontes versionadas para derivar o DDL. Valide instalação limpa, reexecução, checksum e isolamento de privilégios em PostgreSQL descartável.

## Ferramentas no NixOS

Procure primeiro um `flake.nix` aplicável. Se o pacote de verificação não estiver declarado, use `nix-shell -p <pacote> --run '<comando>'` ou `nix shell nixpkgs#<pacote> --command <comando>` em vez de instalar globalmente; registre comando e versão e não altere o host ativo.

## Escopo aprovado desta fase

- Todos os testes usam o PostgreSQL do projeto descartável `nss-v1`.
- É permitido apagar e recriar os dados/volumes do `nss-v1` e aplicar o schema atual diretamente. Não é necessário manter compatibilidade com cada commit anterior nem executar migrations de upgrade nesta fase: não há primeira versão publicada com backend.
- O aceite é o snapshot atual funcionar de forma segura e coerente; migrations para upgrades de produção serão tratadas posteriormente.
- DT-10, DT-11 e DT-13 ficam por último.
