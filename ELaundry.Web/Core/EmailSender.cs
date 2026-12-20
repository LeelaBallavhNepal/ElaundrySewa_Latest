using MailKit.Net.Smtp;
using MailKit.Security;
using Microsoft.AspNetCore.Identity.UI.Services;
using Microsoft.Extensions.Options;
using MimeKit;

namespace ELaundry.Web.Core
{
    public class EmailSender : IEmailSender
    {
        private readonly ILogger _logger;

        public EmailSender(IOptions<EmailSettings> optionsAccessor,
                           ILogger<EmailSender> logger)
        {
            Options = optionsAccessor.Value;
            _logger = logger;
        }

        public EmailSettings Options { get; } //Set with Secret Manager.

        public async Task SendEmailAsync(string toEmail, string subject, string message)
        {
            if (string.IsNullOrEmpty(Options.SenderEmail))
            {
                throw new Exception("Null Config");
            }
            // .test addresses can never receive mail, so test runs don't go out through the real mailbox.
            if (toEmail.EndsWith(".test", StringComparison.OrdinalIgnoreCase))
            {
                var folder = Directory.CreateDirectory(Path.Combine(Path.GetTempPath(), "elaundry-test-mail")).FullName;
                await File.WriteAllTextAsync(Path.Combine(folder, toEmail + ".html"), message);
                _logger.LogInformation("Test address: email saved in {Folder} instead of being sent.", folder);
                return;
            }
            await Execute(subject, message, toEmail);
        }

        public async Task Execute(string subject, string message, string toEmail)
        {
            var emailMessage = new MimeMessage();

            emailMessage.From.Add(new MailboxAddress(Options.SenderName, Options.SenderEmail));
            emailMessage.To.Add(new MailboxAddress(toEmail, toEmail));
            emailMessage.Subject = subject;

            var bodyBuilder = new BodyBuilder { HtmlBody = message };
            emailMessage.Body = bodyBuilder.ToMessageBody();

            using (var client = new SmtpClient())
            {
                await client.ConnectAsync(Options.SmtpServer, Options.SmtpPort, SecureSocketOptions.StartTls);
                await client.AuthenticateAsync(Options.SmtpUsername, Options.SmtpPassword);
                await client.SendAsync(emailMessage);
                await client.DisconnectAsync(true);
            }
        }
    }
}
