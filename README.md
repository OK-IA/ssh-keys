# OK IA - SSH Keys

Chaves SSH centralizadas da equipe OK IA. Gerencia acesso seguro a servidores via um unico comando.

## Setup Rapido

Execute como root no servidor:

```bash
curl -fsSL https://raw.githubusercontent.com/OK-IA/ssh-keys/main/setup.sh | bash
```

Ou com wget:

```bash
wget -qO- https://raw.githubusercontent.com/OK-IA/ssh-keys/main/setup.sh | bash
```

## O que o script faz

1. Cria usuario `administrator` com sudo (pede senha na hora)
2. Baixa as chaves SSH da equipe deste repositorio
3. Instala as chaves no `root` e no `administrator`
4. Configura SSH seguro:
   - Porta **22222**
   - Root: somente chave SSH (sem senha)
   - Senha desabilitada globalmente (exceto `administrator`)
   - MaxAuthTries: 3, LoginGraceTime: 30s
   - Sessoes ociosas desconectadas apos 10min
5. Reinicia o servico SSH

## Apos o setup

**Dia a dia** (chave SSH):

```bash
ssh -p 22222 root@IP_DO_SERVIDOR
```

**Emergencia** (caso perca a chave):

```bash
ssh -p 22222 administrator@IP_DO_SERVIDOR
# digita a senha definida no setup
sudo su -
```

## Atualizar chaves em servidor existente

Para adicionar novas chaves a um servidor ja configurado, rode o script novamente. Chaves existentes nao sao duplicadas:

```bash
curl -fsSL https://raw.githubusercontent.com/OK-IA/ssh-keys/main/setup.sh | bash
```

Para sincronizar completamente (remover chaves de ex-membros):

```bash
curl -fsSL https://raw.githubusercontent.com/OK-IA/ssh-keys/main/setup.sh | bash -s -- --sync
```

## Gerenciar membros

### Adicionar membro

1. Peca a chave publica da pessoa: `cat ~/.ssh/id_ed25519.pub`
2. Edite o arquivo `authorized_keys` neste repo
3. Adicione a chave com um comentario identificando o membro
4. Commit e push

### Remover membro

1. Edite o arquivo `authorized_keys` neste repo
2. Remova a linha da chave do membro
3. Commit e push
4. Nos servidores ativos, rode o script com `--sync` para remover a chave

### Gerar nova chave SSH

Se um membro ainda nao tem chave:

```bash
ssh-keygen -t ed25519 -C "nome@empresa"
cat ~/.ssh/id_ed25519.pub
```

## Seguranca

- Este repositorio e **publico** por design: chaves publicas SSH sao seguras para compartilhar
- Chaves **privadas** nunca devem ser adicionadas aqui
- O `git log` serve como audit trail de quem teve acesso e quando
- Senha habilitada apenas para `administrator` via Match block no sshd_config
