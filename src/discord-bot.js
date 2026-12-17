import {
  ActionRowBuilder,
  Client,
  Events,
  GatewayIntentBits,
  ModalBuilder,
  REST,
  Routes,
  TextInputBuilder,
  TextInputStyle
} from "discord.js";
import { AccountApiError, submitSignup, validateRegistration } from "./account-api.js";

const MODAL_CUSTOM_ID = "bully-online-register";

export async function startDiscordBot({ store, accountApiUrl }) {
  const token = process.env.DISCORD_TOKEN;
  if (!token) {
    console.log("Discord bot disabled: DISCORD_TOKEN is not set.");
    return null;
  }

  const client = new Client({ intents: [GatewayIntentBits.Guilds] });

  const allowedRoleIds = (process.env.DISCORD_ALLOWED_ROLE_IDS ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);

  client.once(Events.ClientReady, (readyClient) => {
    console.log(`Discord bot ready as ${readyClient.user.tag}`);
  });

  client.on(Events.InteractionCreate, async (interaction) => {
    if (interaction.isChatInputCommand() && interaction.commandName === "register") {
      if (allowedRoleIds.length > 0) {
        const memberRoleIds = interaction.member?.roles?.cache?.keys
          ? [...interaction.member.roles.cache.keys()]
          : [];
        if (!allowedRoleIds.some((roleId) => memberRoleIds.includes(roleId))) {
          await interaction.reply({
            content: "You do not have permission to register a game account.",
            ephemeral: true
          });
          return;
        }
      }

      const modal = new ModalBuilder()
        .setCustomId(MODAL_CUSTOM_ID)
        .setTitle("Register Bully Online");

      modal.addComponents(
        new ActionRowBuilder().addComponents(
          new TextInputBuilder()
            .setCustomId("username")
            .setLabel("Game username")
            .setStyle(TextInputStyle.Short)
            .setRequired(true)
            .setMinLength(3)
            .setMaxLength(24)
        ),
        new ActionRowBuilder().addComponents(
          new TextInputBuilder()
            .setCustomId("password")
            .setLabel("Password")
            .setStyle(TextInputStyle.Short)
            .setRequired(true)
            .setMinLength(8)
            .setMaxLength(128)
        ),
        new ActionRowBuilder().addComponents(
          new TextInputBuilder()
            .setCustomId("confirm")
            .setLabel("Confirm password")
            .setStyle(TextInputStyle.Short)
            .setRequired(true)
            .setMinLength(8)
            .setMaxLength(128)
        )
      );

      await interaction.showModal(modal);
      return;
    }

    if (interaction.isModalSubmit() && interaction.customId === MODAL_CUSTOM_ID) {
      await interaction.deferReply({ ephemeral: true });
      const username = interaction.fields.getTextInputValue("username").trim();
      const password = interaction.fields.getTextInputValue("password");
      const confirm = interaction.fields.getTextInputValue("confirm");

      const validationError = validateRegistration({ username, password, confirm });
      if (validationError) {
        await interaction.editReply({ content: validationError });
        return;
      }

      const existing = await store.findByDiscordId(interaction.user.id);
      if (existing) {
        await interaction.editReply({
          content: `This Discord account is already linked to game username "${existing.username}".`
        });
        return;
      }

      try {
        await submitSignup({
          baseUrl: accountApiUrl,
          username,
          password,
          confirm,
          remoteIp: "127.0.0.1"
        });

        const reserved = await store.reserve(interaction.user.id, username);
        if (!reserved.ok) {
          await interaction.editReply({
            content: `The account was created, but the Discord mapping could not be saved: ${reserved.reason}`
          });
          return;
        }

        await interaction.editReply({
          content: `Account "${username}" registered successfully. You can now sign in in-game.`
        });
      } catch (error) {
        await interaction.editReply({
          content:
            error instanceof AccountApiError
              ? `Registration failed: ${error.message}`
              : "Registration failed because the game account service is unavailable."
        });
      }
    }
  });

  await client.login(token);

  const rest = new REST({ version: "10" }).setToken(token);
  const command = {
    name: "register",
    description: "Create a Bully Online game account"
  };
  const applicationId = process.env.DISCORD_APPLICATION_ID ?? client.application?.id;
  if (!applicationId) {
    throw new Error("DISCORD_APPLICATION_ID is required.");
  }
  if (process.env.DISCORD_GUILD_ID) {
    await rest.put(
      Routes.applicationGuildCommands(applicationId, process.env.DISCORD_GUILD_ID),
      { body: [command] }
    );
  } else {
    await rest.put(Routes.applicationCommands(applicationId), { body: [command] });
  }

  return client;
}
